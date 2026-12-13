import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Clé de signature des versions installées chez les commerçants : android/key.properties en
// local (jamais dans Git), variables d'environnement en CI. Sans elle, la version « release »
// est signée avec la clé de debug et ne doit pas être distribuée (docs/exploitation.md).
val proprietesCle = Properties().apply {
    val fichier = rootProject.file("key.properties")
    if (fichier.exists()) fichier.inputStream().use { load(it) }
}

fun cle(nom: String, variable: String): String? =
    proprietesCle.getProperty(nom) ?: System.getenv(variable)

val fichierCle = cle("storeFile", "SUGUPREDICT_KEYSTORE")

android {
    namespace = "ml.sugupredict.sugupredict"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Définitif dès la première installation du pilote : le changer = une autre application.
        applicationId = "ml.sugupredict.sugupredict"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (fichierCle != null) {
            create("sugupredict") {
                storeFile = file(fichierCle)
                storePassword = cle("storePassword", "SUGUPREDICT_KEYSTORE_PASSWORD")
                keyAlias = cle("keyAlias", "SUGUPREDICT_KEY_ALIAS")
                keyPassword = cle("keyPassword", "SUGUPREDICT_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (fichierCle != null) {
                signingConfigs.getByName("sugupredict")
            } else {
                logger.warn("SuguPredict : pas de clé de signature, APK signé avec la clé de debug.")
                signingConfigs.getByName("debug")
            }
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
