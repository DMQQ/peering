plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
}

android {
    testOptions.unitTests.isReturnDefaultValues = true
    testOptions.unitTests.isIncludeAndroidResources = true
    namespace = "pl.dmq.peering"
    compileSdk = 35

    defaultConfig {
        applicationId = "pl.dmq.peering"
        minSdk = 29
        targetSdk = 35
        versionCode = 1
        versionName = "0.1.0"
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            ndk { abiFilters += "arm64-v8a" }
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    packaging {
        // Every BouncyCastle jar (sshj brings three) carries its own copy of these multi-release manifests.
        resources.excludes += "META-INF/versions/*/OSGI-INF/MANIFEST.MF"
    }
}

kotlin { jvmToolchain(17) }

// The native QUIC library (`android/quic`), built for the device with cargo-ndk and packaged beside the app's own code. The
// connection's TLS key stays in the Keystore: the library calls back into Kotlin to sign.
val quicDirectory = rootProject.projectDir.resolve("quic")
val quicLibraries = layout.buildDirectory.dir("quic-jniLibs")
val quicAbis = listOf("arm64-v8a", "x86_64")

fun androidNdk(): String? {
    System.getenv("ANDROID_NDK_HOME")?.let { return it }
    val sdk = rootProject.file("local.properties").takeIf { it.exists() }?.readLines()
        ?.firstOrNull { it.startsWith("sdk.dir=") }?.substringAfter("=") ?: System.getenv("ANDROID_HOME") ?: return null
    return File(sdk, "ndk").listFiles()?.filter { it.isDirectory }?.maxByOrNull { it.name }?.path
}

val buildQuicAndroid = tasks.register<Exec>("buildQuicAndroid") {
    workingDir = quicDirectory
    commandLine(listOf("cargo", "ndk") + quicAbis.flatMap { listOf("-t", it) } + listOf("-o", quicLibraries.get().asFile.path, "build", "--release"))
    environment("PATH", System.getenv("PATH").orEmpty() + File.pathSeparator + File(System.getProperty("user.home"), ".cargo/bin").path)
    androidNdk()?.let { environment("ANDROID_NDK_HOME", it) }
    inputs.dir(quicDirectory.resolve("src"))
    inputs.file(quicDirectory.resolve("Cargo.toml"))
    inputs.dir(rootProject.projectDir.resolve("../windows/crates/peering-quic/src"))
    inputs.dir(rootProject.projectDir.resolve("../windows/crates/peering-wire/src"))
    outputs.dir(quicLibraries)
    // cargo-ndk also copies quiche's own shared library, which the app does not use.
    doLast {
        quicLibraries.get().asFile.walkTopDown().filter { it.isFile && it.name != "libpeering_quic_jni.so" }.forEach { it.delete() }
    }
}

android.sourceSets.getByName("main").jniLibs.srcDir(quicLibraries)
tasks.configureEach { if (name.startsWith("merge") && name.endsWith("JniLibFolders")) dependsOn(buildQuicAndroid) }

dependencies {
    implementation(project(":core:platform"))
    implementation(project(":core:quic"))
    implementation(project(":core:sshj"))
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.webkit)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.process)
    implementation(libs.androidx.navigation.compose)
    implementation(libs.okhttp)
    implementation(libs.compose.material.icons.core)
    implementation(libs.compose.material.icons.extended)
    implementation(libs.androidx.core.splashscreen)
    implementation(libs.androidx.biometric)
    implementation(libs.androidx.camera.core)
    implementation(libs.androidx.camera.camera2)
    implementation(libs.androidx.camera.lifecycle)
    implementation(libs.androidx.camera.view)
    implementation(libs.zxing.core)
    implementation(libs.billing.ktx)
    implementation(libs.androidx.glance.appwidget)
    implementation(libs.kotlinx.serialization.json)
    testImplementation(libs.junit)
    testImplementation(testFixtures(project(":core:session")))
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
    testImplementation(libs.robolectric)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.ui.test.junit4)
    debugImplementation(libs.compose.ui.test.manifest)
}
