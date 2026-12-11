package com.wifimaster.wifi_master

import kotlin.math.ln
import kotlin.math.pow

/** Một mạng đang thấy. [gen]: thế hệ Wi-Fi (4, 5, 6, 7; 0 = cũ/không rõ). */
data class Ap(val ssid: String, val dbm: Int, val mhz: Int, val gen: Int, val widthMhz: Int, val security: String)

/** Những gì đã đo được trong các lần kết nối trước. */
data class Stats(val speedMbps: Double? = null, val connects: Int = 0, val drops: Int = 0)

enum class Priority(val speedWeight: Double) { SPEED(0.8), BALANCED(0.5), STABLE(0.2) }

sealed interface Action {
    data object None : Action
    /** Wi-Fi đang tắt: chỉ báo, không bao giờ tự bật. */
    data class Notify(val ssids: List<String>) : Action
    data class Suggest(val ap: Ap) : Action
}

/** Chấm điểm. Không biết trước tốc độ Internet của mạng chưa vào, nên ước lượng từ sóng + lịch sử. */
object Score {
    fun signal(dbm: Int) = ((dbm + 85) / 35.0).coerceIn(0.0, 1.0)

    fun estimateMbps(ap: Ap): Double {
        val width = ap.widthMhz.coerceIn(20, 160)
        val peak = when {
            ap.gen >= 6 -> 7.5 * width
            ap.gen == 5 -> 5.4 * width
            ap.gen == 4 -> 3.6 * width
            else -> 25.0
        } * (if (ap.mhz < 3000) 0.6 else 1.0) // 2.4 GHz thường đông và nhiễu
        return peak * signal(ap.dbm).pow(1.5)
    }

    fun of(ap: Ap, s: Stats, p: Priority): Double {
        val est = estimateMbps(ap)
        val mbps = s.speedMbps?.let { (est + it) / 2 } ?: est
        val speed = (ln(1 + mbps) / ln(1001.0)).coerceIn(0.0, 1.0)
        val stable = 0.7 * signal(ap.dbm) + 0.3 * (1 - s.drops.toDouble() / (s.connects + 3)).coerceIn(0.0, 1.0)
        return 100 * (p.speedWeight * speed + (1 - p.speedWeight) * stable)
    }
}

/** Quyết định khi nào báo, khi nào gợi ý. Thuần logic, không đụng Android, để test được. */
class Advisor {
    companion object {
        const val MARGIN = 12.0            // phải tốt hơn hẳn mới đáng đổi
        const val MIN_DBM = -75
        const val CONFIRM_MS = 20_000L     // tốt hơn liên tục chừng này, qua ít nhất 2 lần quét
        const val REPEAT_MS = 1_800_000L   // không gợi ý lại cùng một mạng sớm hơn
    }

    private var pending: String? = null
    private var pendingSince = 0L
    private var place: Set<String> = emptySet()
    private var emptyScans = 0

    /**
     * [visible]: mọi mạng đang thấy. [saved]: mạng đã lưu và vào được ngay.
     * [trusted]: mạng đã lưu có mật khẩu; chỉ gợi ý nhóm này, không gợi ý mạng mở.
     */
    fun decide(
        now: Long, wifiOn: Boolean, current: String?, hasInternet: Boolean, visible: List<Ap>,
        saved: Set<String>, trusted: Set<String>, notify: Boolean, auto: Boolean, score: (Ap) -> Double,
    ): Action {
        val here = visible.filter { it.ssid in saved && it.dbm >= MIN_DBM }
        if (!wifiOn) {
            pending = null
            return arrived(here, notify)
        }
        place = here.mapTo(HashSet()) { it.ssid } // tắt Wi-Fi tại chỗ thì không báo lại ngay
        emptyScans = 0
        if (!auto) { pending = null; return Action.None }

        val best = here.filter { it.ssid in trusted && it.ssid != current }
            .maxByOrNull(score)
        val currentAp = visible.find { it.ssid == current }
        val better = when {
            best == null -> false
            current == null || !hasInternet -> true
            currentAp == null -> false // chưa rõ chất lượng mạng hiện tại thì để yên
            else -> score(best) - score(currentAp) >= MARGIN
        }
        if (!better) { pending = null; return Action.None }
        if (pending != best!!.ssid) { pending = best.ssid; pendingSince = now; return Action.None }
        if (now - pendingSince < CONFIRM_MS) return Action.None
        pending = null
        return Action.Suggest(best)
    }

    private fun arrived(here: List<Ap>, notify: Boolean): Action {
        val names = here.sortedByDescending { it.dbm }.map { it.ssid }
        if (names.isEmpty()) {
            if (++emptyScans >= 2) place = emptySet() // một lần quét hụt chưa phải là đã rời đi
            return Action.None
        }
        emptyScans = 0
        val sameSpot = names.any { it in place }
        place = names.toSet()
        return if (sameSpot || !notify) Action.None else Action.Notify(names)
    }
}
