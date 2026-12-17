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

    /** Các biến thể băng tần của cùng một tên đều về một khoá, bất kể dấu/cách viết. */
    @Test fun bandKeyMergesBandVariants() {
        val forms = listOf(
            "Nhà", "Nha", "Nhà 5GHz", "Nha 2.4G", "Nha_5G", "NHA-5G",
            "Nhà (2.4G)", "Nha5G", "Nha 5Ghz", "Nha_2.4", "Nha 6G",
        )
        for (f in forms) assertEquals("khác băng tần phải cùng khoá: '$f'", "nha", PasswordTester.bandKey(f))
    }

    /** Số đi liền trong tên thật KHÔNG bị cắt (không có 'g', không có dấu phân cách đứng trước). */
    @Test fun bandKeyKeepsRealNumbers() {
        assertEquals("shop5", PasswordTester.bandKey("Shop5"))
        assertEquals("cafe24", PasswordTester.bandKey("Cafe24"))
        assertEquals("5gstore", PasswordTester.bandKey("5GStore")) // '5g' không ở ranh giới cuối -> giữ
    }

    /** Số băng tần không kèm 'g' chỉ bị cắt ở CUỐI: "Office 5 sao" (số ở giữa) phải giữ nguyên. */
    @Test fun bandKeyKeepsMiddleNumberWithoutG() {
        assertEquals("office5sao", PasswordTester.bandKey("Office 5 sao"))
    }

    /** Hai tên khác nhau thật sự không được gộp nhầm. */
    @Test fun bandKeyKeepsDistinctNamesApart() {
        assertEquals("belletea", PasswordTester.bandKey("Belle Tea"))
        assertTrue(PasswordTester.bandKey("Home office") != PasswordTester.bandKey("Home"))
    }
}
