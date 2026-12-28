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
        versionCode = 2
        versionName = "0.1.2"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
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
            // Without a release key the build gets the machine's debug key. It can be
            // installed by hand, but not updated by a build from another machine.
            signingConfig = signingConfigs[if (hasProperty("kalasKeystore")) "release" else "debug"]
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    testBuildType = "release" // test exactly what is given to people
    sourceSets["main"].assets.srcDir(repoRoot.resolve("layout"))
    sourceSets["main"].jniLibs.srcDir(nativeLibs)
}

kotlin {
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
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
