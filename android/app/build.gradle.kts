import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Clave de publicación: android/key.properties (no se sube al repositorio;
// ver «Clave de publicación» en el README). storeFile puede ser una ruta absoluta.
val releaseKey: Properties? = rootProject.file("key.properties").takeIf { it.exists() }?.let { f ->
    Properties().apply { f.inputStream().use { load(it) } }
}

android {
    namespace = "com.tuempresa.facturas_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.tuempresa.facturas_app"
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
        if (releaseKey != null) {
            create("release") {
                storeFile = file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Siempre con la clave de publicación: con otra clave los teléfonos
            // no aceptan el APK como actualización (hay que desinstalar).
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

// Sin la clave de publicación no se compila un APK de release: así nunca se
// reparte uno firmado con la clave de depuración de este ordenador.
gradle.taskGraph.whenReady {
    if (releaseKey == null && allTasks.any { it.project == project && it.name.contains("Release") && it.name.startsWith("assemble") }) {
        throw GradleException(
            "Falta android/key.properties con la clave de publicación de Vendora. " +
                "Cópialo de tu copia de seguridad o mira «Clave de publicación» en el README.")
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

// Al compilar, deja también una copia del APK con el nombre de la app y su
// versión (la de pubspec.yaml) junto a la de Flutter:
// build/app/outputs/flutter-apk/Vendora-1.5.0.apk (Vendora-1.5.0-debug.apk en debug).
val apkName = "Vendora"
afterEvaluate {
    listOf("release", "debug").forEach { type ->
        tasks.findByName("assemble${type.replaceFirstChar { it.uppercase() }}")?.doLast {
            val version = android.defaultConfig.versionName
            val apk = layout.buildDirectory.file("outputs/apk/$type/app-$type.apk").get().asFile
            if (apk.exists()) {
                val suffix = if (type == "release") "" else "-$type"
                val target = layout.buildDirectory.file("outputs/flutter-apk/$apkName-$version$suffix.apk").get().asFile
                apk.copyTo(target, overwrite = true)
                println("APK con nombre: ${target.absolutePath}")
            }
        }
    }
}
