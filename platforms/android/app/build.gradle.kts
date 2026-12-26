plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

val repoRoot = rootDir.resolve("../..")
val nativeLibs = layout.buildDirectory.dir("rustJniLibs")

android {
    namespace = "com.kalas.tamiltypewriter"
    compileSdk = 36
    // r28 and later align native libraries for 16 KB pages, which Play requires.
    ndkVersion = "28.2.13676358"

    defaultConfig {
        applicationId = "com.kalas.tamiltypewriter"
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }
    signingConfigs {
        create("release") {
            // Set these in ~/.gradle/gradle.properties or the CI secrets, never here.
            (findProperty("kalasKeystore") as String?)?.let {
                storeFile = file(it)
                storePassword = findProperty("kalasKeystorePassword") as String?
                keyAlias = findProperty("kalasKeyAlias") as String?
                keyPassword = findProperty("kalasKeyPassword") as String?
            }
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            if (hasProperty("kalasKeystore")) signingConfig = signingConfigs["release"]
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    sourceSets["main"].assets.srcDir(repoRoot.resolve("layout"))
    sourceSets["main"].jniLibs.srcDir(nativeLibs)
}

kotlin {
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
}

/** Needs: cargo install cargo-ndk; rustup target add the four targets. */
val buildRust by tasks.registering(Exec::class) {
    workingDir = repoRoot
    environment("ANDROID_NDK_HOME", android.ndkDirectory.absolutePath)
    commandLine(
        "cargo", "ndk", "-t", "arm64-v8a", "-t", "armeabi-v7a", "-t", "x86_64", "-t", "x86",
        "--platform", "28", "-o", nativeLibs.get().asFile.absolutePath,
        "build", "--release", "-p", "kalas-tamil-jni",
    )
}
tasks.matching { it.name == "preBuild" }.configureEach { dependsOn(buildRust) }

/** Local unit tests load the bridge built for the development machine. */
val buildRustHost by tasks.registering(Exec::class) {
    workingDir = repoRoot
    commandLine("cargo", "build", "--release", "-p", "kalas-tamil-jni")
}
tasks.withType<Test>().configureEach {
    dependsOn(buildRustHost)
    systemProperty("java.library.path", repoRoot.resolve("target/release").absolutePath)
    systemProperty("kalas.layout", repoRoot.resolve("layout/tamil-old-typewriter.json").absolutePath)
}
