package cidian.ui

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import cidian.core.Account
import cidian.core.Ledger
import cidian.core.Site
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Keeps the token encrypted with a key that only lives in this device's key store. */
private class Vault(context: Context) {
    private val prefs = context.getSharedPreferences("vault", Context.MODE_PRIVATE)
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey("account", null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder("account", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    fun read(): String? = prefs.getString("account", null)?.let { text -> runCatching { val b = Base64.decode(text, Base64.NO_WRAP); val c = Cipher.getInstance("AES/GCM/NoPadding"); c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, b, 0, 12)); String(c.doFinal(b, 12, b.size - 12)) }.getOrNull() }
    fun write(text: String?): Boolean {
        if (text == null) { prefs.edit().remove("account").apply(); return true }
        return runCatching { val c = Cipher.getInstance("AES/GCM/NoPadding"); c.init(Cipher.ENCRYPT_MODE, key()); prefs.edit().putString("account", Base64.encodeToString(c.iv + c.doFinal(text.toByteArray()), Base64.NO_WRAP)).apply() }.onFailure { Log.w("CiDian", "token not kept", it) }.isSuccess
    }
}

/** Keeps the word sheet the same on every device signed in to the same account. */
class Sync(context: Context, private val scope: CoroutineScope, private val shelf: Shelf) {
    sealed interface State { data object Idle : State; data object Working : State; class Done(val at: Long) : State; class Failed(val why: String) : State }
    class Trouble(message: String, val signedOut: Boolean = false) : Exception(message)
    class Reply(val status: Int, val text: String)
    fun interface Net { suspend fun call(method: String, address: String, token: String?, body: String?): Reply }

    private val vault = Vault(context)
    var net: Net = Net(::send)
    var account by mutableStateOf(vault.read()?.let { runCatching { Site.json.decodeFromString<Account>(it) }.getOrNull() }); private set
    /** The site no longer takes the token. Everything is still here; signing in again carries on. */
    var expired by mutableStateOf(false); private set
    var state by mutableStateOf<State>(State.Idle); private set
    private var later: Job? = null; private var running: Job? = null; private var again = false; private var watching: Job? = null

    suspend fun signIn(name: String, password: String) {
        val body = withContext(Dispatchers.Default) { Site.signIn(name, password) }
        val made = read<Account>(net.call("POST", "$ACCOUNTS/api/login", null, body), true)
        expired = false; account = made; vault.write(Site.json.encodeToString(Account.serializer(), made)); shelf.enter(made.uid); run()
    }
    fun signOut() {
        val gone = account ?: return; later?.cancel(); running?.cancel(); running = null; again = false
        account = null; expired = false; state = State.Idle; vault.write(null)
        scope.launch { runCatching { net.call("POST", "$ACCOUNTS/api/logout", gone.token, "{}") } }
    }

    /** Something changed here: up it goes in a moment, with whatever else is tapped until then. A run of cards changes with every tap, so that waits for a longer pause. */
    fun touch(after: Long = 1200) { if (account == null) return; later?.cancel(); later = scope.launch { delay(after); run() } }
    /** While the app is on screen, looks for news every so often. */
    fun watch(on: Boolean) {
        watching?.cancel(); watching = null
        if (on) watching = scope.launch { while (isActive) { if (shelf.book != null) run(); delay(if (shelf.book == null) 500 else 20_000) } }
        else if (shelf.ledger?.dirty == true && account != null) run()
    }
    /** Belongs to the app, not to the page that asked: leaving the page must not stop it. */
    fun run() {
        if (running?.isActive == true) { again = true; return }
        if (account == null || expired || shelf.ledger == null) return
        running = scope.launch { do { again = false; once() } while (again && state !is State.Failed) }
    }
    private suspend fun once() {
        val me = account ?: return; val ledger = shelf.ledger ?: return
        if (state !is State.Done || ledger.dirty) state = State.Working
        try {
            val sent = if (ledger.dirty) withContext(Dispatchers.Default) { ledger.journal.latest } else null
            val body = sent?.let { withContext(Dispatchers.Default) { Site.json.encodeToString(cidian.core.Journal.serializer(), ledger.news) } }
            val address = "$SHEETS/api/sheet?rev=${ledger.rev}"; var tries = 0; var reply: Reply
            while (true) try { reply = if (body != null) net.call("POST", address, me.token, body) else net.call("GET", address, me.token, null); break } catch (e: Trouble) { if (++tries > 2) throw e; delay(tries * 900L) }
            val answer = withContext(Dispatchers.Default) { read<Ledger.Answer>(reply, false) }
            if (account != me) return
            shelf.take(answer, sent); state = State.Done(System.currentTimeMillis())
        } catch (e: Trouble) { if (account != me) return; if (e.signedOut) expired = true; state = State.Failed(e.message!!) }
    }

    companion object {
        const val ACCOUNTS = "https://shouji.kkpcenluv.fun"; const val SHEETS = "https://cidian.kkpcenluv.fun"
        @Serializable private class Why(val error: String)
        private inline fun <reified T> read(reply: Reply, signingIn: Boolean): T {
            if (reply.status == 200) runCatching { return Site.json.decodeFromString<T>(reply.text) }
            if (reply.status == 401 && !signingIn) throw Trouble("登录过期了，重新登录就会接着同步。", true)
            throw Trouble(runCatching { Site.json.decodeFromString<Why>(reply.text).error }.getOrNull()?.let { if (it.endsWith("。")) it else "$it。" } ?: "网站的回应不对，过一会儿再试。")
        }
        private suspend fun send(method: String, address: String, token: String?, body: String?): Reply = withContext(Dispatchers.IO) {
            try {
                val c = URL(address).openConnection() as HttpURLConnection
                try {
                    c.instanceFollowRedirects = false // so the token never goes to another site
                    c.connectTimeout = 12_000; c.readTimeout = 20_000; c.useCaches = false; c.requestMethod = method; c.setRequestProperty("x-shouji", "app")
                    if (token != null) c.setRequestProperty("Authorization", "Bearer $token")
                    if (body != null) { c.doOutput = true; c.setRequestProperty("Content-Type", "application/json"); c.outputStream.use { it.write(body.toByteArray()) } }
                    val code = c.responseCode; Reply(code, (if (code in 200..299) c.inputStream else c.errorStream)?.use { it.readBytes().decodeToString() }.orEmpty())
                } finally { c.disconnect() }
            } catch (e: IOException) {
                throw Trouble("连不上网站：" + when (e) { is java.net.UnknownHostException -> "没有网，或者找不到地址"; is java.net.SocketTimeoutException -> "等太久没有回应"; is javax.net.ssl.SSLException -> "安全连接没建起来"; else -> "传到一半断了" } + "。过一会儿会自动再试。")
            }
        }
    }
}
