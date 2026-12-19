plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.wifimaster.wifi_master"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.wifimaster.wifi_master"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 30
        // Từ targetSdk 29, Android không cho app đọc danh sách Wi-Fi đã lưu, là thứ nút đồng bộ cần.
        // Đổi lại, app không đưa lên Google Play được.
        targetSdk = 28
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Bản demo (tool/map_demo.dart) có mã riêng để cài cạnh app thật.
        val demo = project.hasProperty("demo")
        if (demo) applicationIdSuffix = ".demo"
        manifestPlaceholders["appLabel"] = if (demo) "wifiMaster Demo" else "wifiMaster"
    }

    lint {
        // Quy định của Google Play, không áp dụng: app cài trực tiếp (xem targetSdk).
        disable += "ExpiredTargetSdkVersion"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // ShellDump chỉ được gọi từ adb (app_process); R8 sẽ xoá nếu bật minify.
            isMinifyEnabled = false
            isShrinkResources = false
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

// Đóng gói APK module trợ năng (:helper) vào assets/helper.apk để wifiMaster tự cài / gỡ.
// Module ký bằng khoá debug, cùng khoá với app chính (release cũng đang ký bằng khoá debug).
val helperAssets = layout.buildDirectory.dir("generated/helperAssets")
val copyHelperApk = tasks.register<Copy>("copyHelperApk") {
    dependsOn(":helper:assembleDebug")
    from(project(":helper").layout.buildDirectory.file("outputs/apk/debug/helper-debug.apk"))
    into(helperAssets)
    rename { "helper.apk" }
}
android.sourceSets.getByName("main").assets.srcDir(helperAssets.get().asFile) // thư mục cố định; preBuild lo chép trước
tasks.named("preBuild") { dependsOn(copyHelperApk) }

dependencies {
    // adb client trong app: tự pair và chạy lệnh dưới quyền shell qua Wireless debugging của chính máy.
    implementation("com.github.MuntashirAkon:libadb-android:3.1.1")
    implementation("org.conscrypt:conscrypt-android:2.5.3") // libadb dùng qua reflection cho TLS
    implementation("org.bouncycastle:bcpkix-jdk15to18:1.81") // tạo chứng chỉ tự ký cho khoá adb
    testImplementation("junit:junit:4.13.2")
}
