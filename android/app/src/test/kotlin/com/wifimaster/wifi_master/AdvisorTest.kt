package com.wifimaster.wifi_master

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AdvisorTest {
    private val weak = Ap("A", -74, 2437, 4, 20, "WPA2")
    private val strong = Ap("B", -50, 5180, 6, 80, "WPA2")
    private val all = setOf("A", "B", "C")

    private fun Advisor.at(
        t: Long, aps: List<Ap> = listOf(weak, strong), current: String? = "A", wifiOn: Boolean = true, net: Boolean = true,
        saved: Set<String> = all, trusted: Set<String> = all, auto: Boolean = true, notify: Boolean = true,
    ) = decide(t, wifiOn, current, net, aps, saved, trusted, notify, auto) { Score.of(it, Stats(), Priority.BALANCED) }

    @Test fun suggestsOnlyAfterConfirmation() {
        val a = Advisor()
        assertEquals(Action.None, a.at(0))
        assertEquals(Action.None, a.at(5_000))
        assertEquals(Action.Suggest(strong), a.at(21_000))
    }

    @Test fun staysOnTheBetterNetwork() {
        val a = Advisor()
        for (t in 0L..300_000L step 30_000) assertEquals(Action.None, a.at(t, current = "B"))
    }

    @Test fun smallDifferenceIsIgnored() {
        val a = Advisor(); val twin = strong.copy(ssid = "C", dbm = -52)
        for (t in 0L..300_000L step 30_000) assertEquals(Action.None, a.at(t, listOf(strong, twin), current = "C"))
    }

    @Test fun noInternetAllowsWeakerNetwork() {
        val a = Advisor()
        a.at(0, current = "B", net = false)
        assertEquals(Action.Suggest(weak), a.at(30_000, current = "B", net = false))
    }

    @Test fun neverSuggestsUntrustedOrUnsavedOrWhenDisabled() {
        for (t in listOf(0L, 30_000L, 60_000L)) {
            assertEquals(Action.None, Advisor().apply { at(0, trusted = setOf("A")) }.at(t, trusted = setOf("A")))
            assertEquals(Action.None, Advisor().apply { at(0, saved = setOf("A")) }.at(t, saved = setOf("A")))
            assertEquals(Action.None, Advisor().apply { at(0, auto = false) }.at(t, auto = false))
        }
    }

    @Test fun wifiOffOnlyNotifiesOncePerPlace() {
        val a = Advisor()
        assertEquals(Action.Notify(listOf("B", "A")), a.at(0, current = null, wifiOn = false))
        for (t in 1L..5L) assertEquals(Action.None, a.at(t * 180_000, current = null, wifiOn = false))
        // Một lần quét hụt không tính là rời đi.
        a.at(1_000_000, emptyList(), null, false)
        assertEquals(Action.None, a.at(1_100_000, current = null, wifiOn = false))
        a.at(1_200_000, emptyList(), null, false); a.at(1_300_000, emptyList(), null, false)
        assertTrue(a.at(1_400_000, current = null, wifiOn = false) is Action.Notify)
    }

    @Test fun notificationRespectsSettingAndWifiJustTurnedOff() {
        assertEquals(Action.None, Advisor().at(0, current = null, wifiOn = false, notify = false))
        val a = Advisor(); a.at(0)
        assertEquals(Action.None, a.at(1000, current = null, wifiOn = false))
    }

    @Test fun priorityChangesTheWinner() {
        val fast = Ap("F", -68, 5180, 6, 160, "WPA2"); val steady = Ap("S", -52, 2437, 4, 20, "WPA2")
        fun s(ap: Ap, p: Priority) = Score.of(ap, Stats(), p)
        assertTrue(s(fast, Priority.SPEED) > s(steady, Priority.SPEED))
        assertTrue(s(fast, Priority.STABLE) < s(steady, Priority.STABLE))
        assertTrue(Score.of(steady, Stats(drops = 8, connects = 10), Priority.STABLE) < s(steady, Priority.STABLE))
    }
}
