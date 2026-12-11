package com.wifimaster.wifi_master

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PasswordTesterTest {
    /** MainActivity gửi status.name.lowercase(); các giá trị này phải khớp với chuỗi bên Dart. */
    @Test fun lowercasedStatusMatchesDart() {
        val sent = PasswordTester.Status.values().map { it.name.lowercase() }.toSet()
        assertEquals(setOf("matched", "wrong", "unsupported", "skipped", "error"), sent)
    }

    @Test fun resultCarriesSsidAndPassword() {
        val r = PasswordTester.Result("Nha", "matkhau123", PasswordTester.Status.MATCHED)
        assertEquals("Nha", r.ssid)
        assertEquals("matkhau123", r.password)
        assertEquals(PasswordTester.Status.MATCHED, r.status)
        assertTrue(r.message == null)
    }

    /** Tên >= 8 ký tự: 3 biến thể viết liền không dấu (thường / hoa chữ đầu / hoa đầu mỗi từ). */
    @Test fun namePasswordsThreeCaseVariantsForLongName() {
        assertEquals(
            listOf("belletea", "Belletea", "BelleTea"),
            PasswordTester.namePasswords("Belle Tea"),
        )
    }

    /** Tên < 8 ký tự: chèn số đếm cho đủ 8 (test -> test1234). */
    @Test fun namePasswordsPadsShortName() {
        val out = PasswordTester.namePasswords("test")
        assertTrue(out.contains("test1234"))
        assertTrue(out.all { it.length >= 8 })
    }

    /** Bỏ dấu tiếng Việt, kể cả đ. "NhaDo" (5) -> chèn số đếm -> "nhado123". */
    @Test fun namePasswordsStripsVietnameseDiacritics() {
        val out = PasswordTester.namePasswords("Nhà Đỏ")
        assertTrue(out.contains("nhado123"))
        assertTrue(out.none { s -> s.any { ch -> ch.code > 127 } }) // không còn ký tự có dấu
    }
}
