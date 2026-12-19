package com.wifimaster.wifi_master.dev

import android.content.Context
import android.os.Build
import io.github.muntashirakon.adb.AbsAdbConnectionManager
import org.bouncycastle.asn1.x500.X500Name
import org.bouncycastle.cert.jcajce.JcaX509CertificateConverter
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.math.BigInteger
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.cert.Certificate
import java.security.cert.CertificateFactory
import java.security.spec.PKCS8EncodedKeySpec
import java.util.Date

/**
 * adb client chạy trong app (libadb-android), nói chuyện với Wireless debugging của CHÍNH máy này
 * (127.0.0.1) để chạy lệnh dưới quyền shell (uid 2000). Khoá RSA + chứng chỉ tự ký được tạo một lần,
 * lưu trong bộ nhớ riêng của app: đã pair rồi thì các lần sau không cần pair lại.
 * Không dùng app Shizuku; cơ chế giống phần tự pair của Shizuku (Apache-2.0).
 */
class LocalAdb(ctx: Context) : AbsAdbConnectionManager() {
    private val key: PrivateKey
    private val cert: Certificate

    init {
        api = Build.VERSION.SDK_INT
        hostAddress = "127.0.0.1"
        val dir = File(ctx.filesDir, "adb").apply { mkdirs() }
        val keyFile = File(dir, "key.pk8")
        val certFile = File(dir, "cert.der")
        synchronized(LocalAdb::class.java) {
            if (!keyFile.exists() || !certFile.exists()) create(keyFile, certFile)
        }
        key = KeyFactory.getInstance("RSA").generatePrivate(PKCS8EncodedKeySpec(keyFile.readBytes()))
        cert = certFile.inputStream().use { CertificateFactory.getInstance("X.509").generateCertificate(it) }
    }

    override fun getPrivateKey() = key
    override fun getCertificate() = cert
    override fun getDeviceName() = "wifiMaster"

    /**
     * Chạy [cmd] qua `shell:` và trả toàn bộ đầu ra (stdout + stderr).
     * Lệnh tách tiến trình thì luồng adb bị đóng ngang và read() ném IOException("Stream closed.")
     * thay vì trả -1: coi như hết dữ liệu.
     */
    fun shell(cmd: String): String {
        openStream("shell:$cmd").use { s ->
            val input = s.openInputStream()
            val out = ByteArrayOutputStream()
            val buf = ByteArray(8192)
            while (true) {
                val n = try { input.read(buf) } catch (e: IOException) {
                    if (e.message?.contains("Stream closed") == true) -1 else throw e
                }
                if (n < 0) break
                out.write(buf, 0, n)
            }
            return out.toString("UTF-8")
        }
    }

    companion object {
        private const val PREF_PAIRED = "self_paired"

        fun paired(c: Context) = DevController.prefs(c).getBoolean(PREF_PAIRED, false)
        fun setPaired(c: Context, v: Boolean) { DevController.prefs(c).edit().putBoolean(PREF_PAIRED, v).apply() }

        private fun create(keyFile: File, certFile: File) {
            val kpg = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }
            val kp = kpg.generateKeyPair()
            val now = System.currentTimeMillis()
            val name = X500Name("CN=wifiMaster")
            val holder = JcaX509v3CertificateBuilder(
                name, BigInteger.valueOf(now), Date(now - 86_400_000L), Date(now + 30L * 365 * 86_400_000L),
                name, kp.public,
            ).build(JcaContentSignerBuilder("SHA256withRSA").build(kp.private))
            val c = JcaX509CertificateConverter().getCertificate(holder)
            keyFile.writeBytes(kp.private.encoded) // PKCS8
            certFile.writeBytes(c.encoded) // DER
        }
    }
}
