package com.wifimaster.wifi_master

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.location.Location
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Mã hoá mật khẩu bằng khoá AES nằm trong Android Keystore. */
object Vault {
    private const val ALIAS = "wifi_master"

    private val key: SecretKey by lazy {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        ks.getKey(ALIAS, null) as? SecretKey
            ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
                init(
                    KeyGenParameterSpec.Builder(
                        ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                    ).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build()
                )
                generateKey()
            }
    }

    fun seal(text: String): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key) }
        return Base64.encodeToString(c.iv + c.doFinal(text.toByteArray()), Base64.NO_WRAP)
    }

    fun open(sealed: String): String {
        val raw = Base64.decode(sealed, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, raw, 0, 12))
        return String(c.doFinal(raw, 12, raw.size - 12))
    }
}

class WifiStore private constructor(ctx: Context) : SQLiteOpenHelper(ctx, "wifi.db", null, 2) {
    companion object {
        @Volatile private var instance: WifiStore? = null
        fun get(ctx: Context) = instance ?: synchronized(this) {
            instance ?: WifiStore(ctx.applicationContext).also { instance = it }
        }

        /** Giao diện đăng ký để vẽ lại khi dữ liệu đổi (gọi trên main thread). */
        @Volatile var onChange: (() -> Unit)? = null
        private val main = Handler(Looper.getMainLooper())
        fun notifyChange() { main.post { onChange?.invoke() } }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE wifi(ssid TEXT PRIMARY KEY, security TEXT NOT NULL DEFAULT '', password TEXT,
               connected INTEGER, lat REAL, lng REAL, accuracy REAL, located INTEGER, address TEXT)"""
        )
        onUpgrade(db, 1, 2)
    }

    override fun onUpgrade(db: SQLiteDatabase, old: Int, new: Int) {
        if (old < 2) {
            db.execSQL("ALTER TABLE wifi ADD COLUMN connects INTEGER NOT NULL DEFAULT 0")
            db.execSQL("ALTER TABLE wifi ADD COLUMN drops INTEGER NOT NULL DEFAULT 0")
            db.execSQL("ALTER TABLE wifi ADD COLUMN speed REAL")
        }
    }

    /** (mạng vào được ngay, mạng có mật khẩu). */
    fun usable(): Pair<Set<String>, Set<String>> = readableDatabase.rawQuery(
        "SELECT ssid, password IS NOT NULL FROM wifi WHERE password IS NOT NULL OR security IN ('OPEN','OWE')", null
    ).use { c ->
        val all = HashSet<String>(); val secured = HashSet<String>()
        while (c.moveToNext()) { all += c.getString(0); if (c.getInt(1) == 1) secured += c.getString(0) }
        all to secured
    }

    /** Trong [ssids], những mạng chưa có vị trí hoặc vị trí đã quá một ngày. */
    fun staleLocations(ssids: List<String>): List<String> {
        val fresh = readableDatabase.rawQuery(
            "SELECT ssid FROM wifi WHERE located > ?", arrayOf((System.currentTimeMillis() - 86_400_000L).toString())
        ).use { c -> buildSet { while (c.moveToNext()) add(c.getString(0)) } }
        return ssids.filter { it !in fresh }
    }

    fun stats(): Map<String, Stats> = readableDatabase.rawQuery("SELECT ssid, speed, connects, drops FROM wifi", null).use { c ->
        buildMap {
            while (c.moveToNext())
                put(c.getString(0), Stats(if (c.isNull(1)) null else c.getDouble(1), c.getInt(2), c.getInt(3)))
        }
    }

    fun countConnect(ssid: String, afterDrop: Boolean) = writableDatabase.execSQL(
        "UPDATE wifi SET connects=connects+1, drops=drops+? WHERE ssid=?", arrayOf<Any>(if (afterDrop) 1 else 0, ssid)
    )

    /** Trung bình trượt, lần đo mới chiếm 30%. */
    fun recordSpeed(ssid: String, mbps: Double) = writableDatabase.execSQL(
        "UPDATE wifi SET speed=COALESCE(speed*0.7 + ?*0.3, ?) WHERE ssid=?", arrayOf<Any>(mbps, mbps, ssid)
    )

    private fun upsert(ssid: String, v: ContentValues, db: SQLiteDatabase = writableDatabase) {
        if (db.update("wifi", v, "ssid=?", arrayOf(ssid)) == 0) {
            db.insertOrThrow("wifi", null, ContentValues(v).apply { put("ssid", ssid) })
        }
    }

    fun list(): List<Map<String, Any?>> = readableDatabase.rawQuery(
        """SELECT ssid, security, password IS NOT NULL, connected, lat, lng, accuracy, located, address
           FROM wifi ORDER BY connected IS NULL, connected DESC, ssid COLLATE NOCASE""", null
    ).use { c ->
        buildList {
            while (c.moveToNext()) add(
                mapOf(
                    "ssid" to c.getString(0), "security" to c.getString(1), "hasPassword" to (c.getInt(2) == 1),
                    "connected" to if (c.isNull(3)) null else c.getLong(3),
                    "lat" to if (c.isNull(4)) null else c.getDouble(4),
                    "lng" to if (c.isNull(5)) null else c.getDouble(5),
                    "accuracy" to if (c.isNull(6)) null else c.getDouble(6),
                    "located" to if (c.isNull(7)) null else c.getLong(7),
                    "address" to c.getString(8),
                )
            )
        }
    }

    fun password(ssid: String): String? =
        readableDatabase.rawQuery("SELECT password FROM wifi WHERE ssid=?", arrayOf(ssid)).use {
            if (it.moveToFirst() && !it.isNull(0)) Vault.open(it.getString(0)) else null
        }

    fun setPassword(ssid: String, password: String) =
        upsert(ssid, ContentValues().apply { put("password", password.ifEmpty { null }?.let(Vault::seal)) })

    /** Mọi cặp (ssid, mật khẩu) đã lưu trong SQLite, để thử cho mạng đang thấy. */
    /** Mọi SSID đang có, kèm mật khẩu (null nếu chưa có). Dùng để so trước khi nhập. */
    fun passwords(): Map<String, String?> =
        readableDatabase.rawQuery("SELECT ssid, password FROM wifi", null).use { c ->
            buildMap { while (c.moveToNext()) put(c.getString(0), if (c.isNull(1)) null else Vault.open(c.getString(1))) }
        }

    fun passwordBook(): List<Pair<String, String>> =
        readableDatabase.rawQuery("SELECT ssid, password FROM wifi WHERE password IS NOT NULL", null).use { c ->
            buildList { while (c.moveToNext()) add(c.getString(0) to Vault.open(c.getString(1))) }
        }

    /** Số mạng đã lưu dùng mỗi mật khẩu (mật khẩu -> số lần). Dùng để thống kê mật khẩu
     *  mẫu nào mở được nhiều mạng nhất, và để ưu tiên thử chúng trước khi quét cho nhanh. */
    fun passwordCounts(): Map<String, Int> {
        val counts = HashMap<String, Int>()
        readableDatabase.rawQuery("SELECT password FROM wifi WHERE password IS NOT NULL", null).use { c ->
            while (c.moveToNext()) {
                val p = Vault.open(c.getString(0))
                if (p.isNotEmpty()) counts[p] = (counts[p] ?: 0) + 1
            }
        }
        return counts
    }

    /** Đọc một mảng JSON mật khẩu từ SharedPreferences("settings").[key]. */
    private fun jsonList(prefs: android.content.SharedPreferences, key: String): List<String> {
        val raw = prefs.getString(key, null) ?: return emptyList()
        return runCatching {
            val arr = org.json.JSONArray(raw)
            buildList { for (i in 0 until arr.length()) arr.optString(i).takeIf { it.isNotEmpty() }?.let { add(it) } }
        }.getOrDefault(emptyList())
    }

    /** Sổ mật khẩu mẫu người dùng tự thêm (settings.passwordBook). */
    fun passwordList(prefs: android.content.SharedPreferences): List<String> = jsonList(prefs, "passwordBook")

    /** Mật khẩu thông dụng dựng sẵn, app Flutter ghi xuống (settings.commonPasswords). */
    fun commonList(prefs: android.content.SharedPreferences): List<String> = jsonList(prefs, "commonPasswords")

    /** Thêm/cập nhật một mục trong sổ mật khẩu, giữ nguyên vị trí đã lưu nếu có. */
    fun saveNetwork(ssid: String, security: String, password: String) =
        upsert(ssid, ContentValues().apply {
            put("security", security)
            put("password", password.ifEmpty { null }?.let(Vault::seal))
        })

    fun connected(ssid: String, security: String?) = upsert(ssid, ContentValues().apply {
        put("connected", System.currentTimeMillis())
        if (!security.isNullOrEmpty()) put("security", security)
    })

    fun locate(ssid: String, l: Location, address: String?) = upsert(ssid, ContentValues().apply {
        put("lat", l.latitude); put("lng", l.longitude); put("accuracy", l.accuracy.toDouble())
        put("located", System.currentTimeMillis()); put("address", address)
    })

    /** Chỉ ghi nếu mạng còn trong lịch sử và chưa đổi vị trí. */
    fun setAddress(ssid: String, lat: Double, lng: Double, address: String) {
        writableDatabase.update(
            "wifi", ContentValues().apply { put("address", address) },
            "ssid=? AND abs(lat-($lat))<1e-6 AND abs(lng-($lng))<1e-6", arrayOf(ssid),
        )
    }

    fun delete(ssid: String) { writableDatabase.delete("wifi", "ssid=?", arrayOf(ssid)) }

    /** Thêm các mạng chưa có trong [add] (ssid, security) và xoá [remove]; được cả hoặc không gì cả. */
    fun sync(add: Map<String, String>, remove: List<String>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            for ((ssid, security) in add) db.insertWithOnConflict(
                "wifi", null, ContentValues().apply { put("ssid", ssid); put("security", security) },
                SQLiteDatabase.CONFLICT_IGNORE,
            )
            remove.forEach { db.delete("wifi", "ssid=?", arrayOf(it)) }
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }

    /** Mọi bản ghi mạng kèm mật khẩu đã giải mã, để sao lưu lên máy chủ theo tài khoản.
     *  Mật khẩu ở dạng rõ (chỉ truyền qua TLS tới máy chủ của chính người dùng). */
    fun exportAll(): List<Map<String, Any?>> = readableDatabase.rawQuery(
        """SELECT ssid, security, password, connected, lat, lng, accuracy, located, address, connects, drops, speed
           FROM wifi""", null
    ).use { c ->
        buildList {
            while (c.moveToNext()) add(
                mapOf(
                    "ssid" to c.getString(0),
                    "security" to (c.getString(1) ?: ""),
                    "password" to if (c.isNull(2)) null else runCatching { Vault.open(c.getString(2)) }.getOrNull(),
                    "connected" to if (c.isNull(3)) null else c.getLong(3),
                    "lat" to if (c.isNull(4)) null else c.getDouble(4),
                    "lng" to if (c.isNull(5)) null else c.getDouble(5),
                    "accuracy" to if (c.isNull(6)) null else c.getDouble(6),
                    "located" to if (c.isNull(7)) null else c.getLong(7),
                    "address" to c.getString(8),
                    "connects" to c.getInt(9),
                    "drops" to c.getInt(10),
                    "speed" to if (c.isNull(11)) null else c.getDouble(11),
                )
            )
        }
    }

    /** Khôi phục các bản ghi từ sao lưu máy chủ. Hợp nhất, không phá: một trường chỉ ghi đè khi
     *  bản khôi phục có giá trị (mật khẩu/vị trí/địa chỉ null thì giữ nguyên bản đang có). */
    fun importAll(items: List<Map<String, Any?>>) {
        fun lng(v: Any?) = (v as? Number)?.toLong()
        fun dbl(v: Any?) = (v as? Number)?.toDouble()
        fun int(v: Any?) = (v as? Number)?.toInt()
        val db = writableDatabase
        db.beginTransaction()
        try {
            for (m in items) {
                val ssid = m["ssid"] as? String ?: continue
                if (ssid.isEmpty()) continue
                val cv = ContentValues().apply {
                    (m["security"] as? String)?.takeIf { it.isNotEmpty() }?.let { put("security", it) }
                    (m["password"] as? String)?.takeIf { it.isNotEmpty() }?.let { put("password", Vault.seal(it)) }
                    lng(m["connected"])?.let { put("connected", it) }
                    dbl(m["lat"])?.let { put("lat", it) }
                    dbl(m["lng"])?.let { put("lng", it) }
                    dbl(m["accuracy"])?.let { put("accuracy", it) }
                    lng(m["located"])?.let { put("located", it) }
                    (m["address"] as? String)?.let { put("address", it) }
                    int(m["connects"])?.let { put("connects", it) }
                    int(m["drops"])?.let { put("drops", it) }
                    dbl(m["speed"])?.let { put("speed", it) }
                }
                // ContentValues rỗng (mạng không mật khẩu/vị trí): chỉ cần bảo đảm bản ghi tồn tại,
                // không ghi đè gì — tránh cả lỗi "update với giá trị rỗng".
                if (cv.size() == 0) {
                    db.insertWithOnConflict(
                        "wifi", null,
                        ContentValues().apply { put("ssid", ssid); put("security", (m["security"] as? String) ?: "") },
                        SQLiteDatabase.CONFLICT_IGNORE,
                    )
                } else {
                    upsert(ssid, cv, db)
                }
            }
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }

    /** [items]: (ssid, security, password?). Không xoá mật khẩu cũ nếu bản nhập không có. */
    fun import(items: List<Triple<String, String, String?>>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            for ((ssid, security, pw) in items) upsert(ssid, ContentValues().apply {
                put("security", security)
                if (pw != null) put("password", Vault.seal(pw))
            }, db)
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }
}
