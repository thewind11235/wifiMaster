plugins { id("com.android.application") }

// Module trợ năng của wifiMaster: một app phụ riêng (com.wifimaster.helper) để gỡ hẳn được khi dùng
// app ngân hàng (ngân hàng chặn máy có app trợ năng cài ngoài CH Play, kể cả khi dịch vụ đang tắt).
// wifiMaster đóng gói sẵn APK này (assets/helper.apk) và tự cài / gỡ. Ký cùng khoá với app chính.
android {
    namespace = "com.wifimaster.helper"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.wifimaster.helper"
        minSdk = 30
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    lint { abortOnError = false; checkReleaseBuilds = false }
}
