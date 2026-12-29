plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("io.github.takahirom.roborazzi")
}

// The signing key is only in the private repository. Without it a release build comes out unsigned.
val key = file("cidian.keystore")

android {
    namespace = "kkpcenluv.cidian"
    compileSdk = 36
    defaultConfig {
        applicationId = "fun.kkpcenluv.cidian"
        minSdk = 26
        targetSdk = 36
        versionCode = 4
        versionName = "1.3"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        resourceConfigurations += listOf("zh-rCN", "en")
    }
    // The word data and fonts are the iPhone app's own files, so both apps always agree.
    sourceSets["main"].assets.srcDir("../../App/Resources")
    androidResources { ignoreAssetsPatterns += listOf("!Assets.xcassets", "!*.xcassets") }
    signingConfigs { if (key.exists()) create("own") { storeFile = key; storePassword = "cidian-android"; keyAlias = "cidian"; keyPassword = "cidian-android" } }
    buildTypes {
        release {
            isMinifyEnabled = true; isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.findByName("own")
        }
        // What the emulator walks through: the release build, signed with the debug key.
        create("trial") { initWith(getByName("release")); matchingFallbacks += "release"; signingConfig = signingConfigs.getByName("debug") }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17); optIn.addAll("androidx.compose.material3.ExperimentalMaterial3Api", "androidx.compose.foundation.ExperimentalFoundationApi", "androidx.compose.foundation.layout.ExperimentalLayoutApi", "kotlinx.serialization.ExperimentalSerializationApi") } }
    buildFeatures { compose = true }
    packaging { resources.excludes += listOf("META-INF/*.version", "META-INF/{AL2.0,LGPL2.1}", "kotlin/**", "DebugProbesKt.bin") }
    testOptions { unitTests { isIncludeAndroidResources = true; all { it.maxHeapSize = "3g"; it.systemProperty("robolectric.pixelCopyRenderMode", "hardware"); System.getenv("ROBOLECTRIC_REPO")?.let { url -> it.systemProperty("robolectric.dependency.repo.url", url); it.systemProperty("robolectric.dependency.repo.id", "mirror") } } } }
    lint { checkReleaseBuilds = false }
}

dependencies {
    val bom = platform("androidx.compose:compose-bom:2025.11.01")
    implementation(bom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16")
    testImplementation(bom)
    testImplementation("androidx.compose.ui:ui-test-junit4")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.50.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.50.0")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
}
