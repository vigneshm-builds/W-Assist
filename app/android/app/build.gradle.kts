import com.android.build.api.artifact.SingleArtifact

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.deadlineradar.deadline_radar"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.deadlineradar.deadline_radar"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Reads the text in photos, with a model that comes inside the app.
    implementation("com.google.mlkit:text-recognition:16.0.1")
    testImplementation("junit:junit:4.13.2")
}

/** Fails when a plugin brings a permission that is not in the list. */
abstract class CheckPermissions : DefaultTask() {
    @get:InputFile
    abstract val manifest: RegularFileProperty

    @get:Input
    abstract val allowed: SetProperty<String>

    @TaskAction
    fun check() {
        val used = Regex("""<uses-permission[^>]*?android:name="([^"]+)"""")
            .findAll(manifest.get().asFile.readText()).map { it.groupValues[1] }.toSet()
        check(used.isNotEmpty()) { "No permission found: does this check still read the manifest?" }
        val extra = used - allowed.get()
        check(extra.isEmpty()) { "Not allowed in this app: $extra" }
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        val task = tasks.register<CheckPermissions>("checkReleasePermissions") {
            manifest.set(variant.artifacts.get(SingleArtifact.MERGED_MANIFEST))
            allowed.set(
                listOf(
                    "POST_NOTIFICATIONS", "RECEIVE_BOOT_COMPLETED", "WAKE_LOCK", "VIBRATE",
                    "SCHEDULE_EXACT_ALARM", "USE_EXACT_ALARM",
                )
                    .map { "android.permission.$it" } +
                    "app.deadlineradar.deadline_radar.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
            )
        }
        tasks.matching { it.name == "assembleRelease" || it.name == "bundleRelease" }
            .configureEach { dependsOn(task) }
    }
}
