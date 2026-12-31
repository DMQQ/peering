plugins {
    alias(libs.plugins.kotlin.jvm)
}

kotlin { jvmToolchain(17) }

dependencies {
    api(project(":core:wire"))
    api(project(":core:session"))
    api(libs.kotlinx.coroutines.core)
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}

// The JVM tests load a host build of the same native library the app ships for Android.
val quicDirectory = rootProject.projectDir.resolve("quic")
val cargoPath = System.getenv("PATH").orEmpty() + File.pathSeparator + File(System.getProperty("user.home"), ".cargo/bin").path

val buildQuicHost = tasks.register<Exec>("buildQuicHost") {
    workingDir = quicDirectory
    commandLine("cargo", "build", "--release")
    environment("PATH", cargoPath)
    inputs.dir(quicDirectory.resolve("src"))
    inputs.file(quicDirectory.resolve("Cargo.toml"))
    inputs.dir(rootProject.projectDir.resolve("../windows/crates/peering-quic/src"))
    inputs.dir(rootProject.projectDir.resolve("../windows/crates/peering-wire/src"))
    outputs.dir(quicDirectory.resolve("target/release"))
}

tasks.test {
    dependsOn(buildQuicHost)
    systemProperty("java.library.path", quicDirectory.resolve("target/release").absolutePath)
}
