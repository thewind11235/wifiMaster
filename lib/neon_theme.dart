import 'package:flutter/material.dart';

/// Bảng màu Neon Cyber tối giản: nền đêm sâu (#070913) kết hợp điểm nhấn
/// xanh cyan (#00F0FF), xanh ngọc (#00FF9D), tím (#9D4EDD) và hồng neon (#FF2E97).
abstract final class NeonColors {
  static const bg = Color(0xFF070913);
  static const surface = Color(0xFF0E1324);
  static const surfaceHigh = Color(0xFF151D35);
  static const surfaceBright = Color(0xFF1D2847);

  static const cyan = Color(0xFF00F0FF);
  static const green = Color(0xFF00FF9D);
  static const purple = Color(0xFF9D4EDD);
  static const magenta = Color(0xFFFF2E97);
  static const amber = Color(0xFFFFB800);
  static const red = Color(0xFFFF4D6D);

  static const textPrimary = Color(0xFFF0F6FF);
  static const textSecondary = Color(0xFF8B9BB4);
  static const border = Color(0xFF223052);
}

/// Tạo viền phát sáng neon nhẹ, tinh tế cho thẻ và nút nổi bật.
List<BoxShadow> neonGlow(Color color, {double blur = 16, double alpha = 0.24, double spread = 0}) => [
  BoxShadow(color: color.withValues(alpha: alpha), blurRadius: blur, spreadRadius: spread),
];

/// Gradient chủ đạo Cyan -> Tím cho nút CTA và điểm nhấn chính.
const neonPrimaryGradient = LinearGradient(
  colors: [NeonColors.cyan, NeonColors.purple],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Theme Neon thống nhất cho toàn bộ ứng dụng.
ThemeData buildNeonTheme({TargetPlatform? platform}) {
  const scheme = ColorScheme.dark(
    primary: NeonColors.cyan,
    onPrimary: Color(0xFF04131A),
    primaryContainer: Color(0xFF0B2B3A),
    onPrimaryContainer: Color(0xFFB8FBFF),
    secondary: NeonColors.purple,
    onSecondary: Color(0xFF140821),
    secondaryContainer: Color(0xFF26153D),
    onSecondaryContainer: Color(0xFFEBD6FF),
    tertiary: NeonColors.green,
    onTertiary: Color(0xFF041D13),
    tertiaryContainer: Color(0xFF0A2E22),
    onTertiaryContainer: Color(0xFFB5FFE0),
    error: NeonColors.red,
    onError: Color(0xFF29060E),
    errorContainer: Color(0xFF3A101C),
    onErrorContainer: Color(0xFFFFC2CE),
    surface: NeonColors.bg,
    onSurface: NeonColors.textPrimary,
    onSurfaceVariant: NeonColors.textSecondary,
    surfaceContainerLowest: Color(0xFF05070E),
    surfaceContainerLow: Color(0xFF0B0F1D),
    surfaceContainer: NeonColors.surface,
    surfaceContainerHigh: NeonColors.surfaceHigh,
    surfaceContainerHighest: NeonColors.surfaceBright,
    outline: NeonColors.border,
    outlineVariant: Color(0xFF1A2540),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    platform: platform,
    colorScheme: scheme,
    scaffoldBackgroundColor: NeonColors.bg,
    canvasColor: NeonColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: NeonColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: NeonColors.textPrimary,
      titleTextStyle: TextStyle(
        color: NeonColors.textPrimary,
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: NeonColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: NeonColors.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: NeonColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: NeonColors.cyan.withValues(alpha: 0.16),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? NeonColors.cyan : NeonColors.textSecondary,
          size: selected ? 25 : 23,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? NeonColors.cyan : NeonColors.textSecondary,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: 0.2,
        );
      }),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: NeonColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: NeonColors.cyan.withValues(alpha: 0.35)),
      ),
      titleTextStyle: const TextStyle(
        color: NeonColors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: const TextStyle(
        color: NeonColors.textSecondary,
        fontSize: 14,
        height: 1.45,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: NeonColors.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: NeonColors.cyan.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: NeonColors.cyan.withValues(alpha: 0.25)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: NeonColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: NeonColors.cyan.withValues(alpha: 0.3)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: NeonColors.surfaceBright,
      contentTextStyle: const TextStyle(color: NeonColors.textPrimary, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: NeonColors.cyan.withValues(alpha: 0.4)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: NeonColors.surfaceHigh,
      hintStyle: const TextStyle(color: NeonColors.textSecondary),
      labelStyle: const TextStyle(color: NeonColors.textSecondary),
      prefixIconColor: NeonColors.cyan,
      suffixIconColor: NeonColors.textSecondary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NeonColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NeonColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NeonColors.cyan, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NeonColors.red),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: NeonColors.cyan,
        foregroundColor: const Color(0xFF04131A),
        disabledBackgroundColor: NeonColors.surfaceBright,
        disabledForegroundColor: NeonColors.textSecondary,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.2),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: NeonColors.cyan,
        side: BorderSide(color: NeonColors.cyan.withValues(alpha: 0.55)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: NeonColors.cyan,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? NeonColors.cyan : NeonColors.textSecondary),
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? NeonColors.cyan.withValues(alpha: 0.28) : NeonColors.surfaceBright),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? NeonColors.cyan : NeonColors.border),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? NeonColors.cyan : Colors.transparent),
      checkColor: WidgetStateProperty.all(const Color(0xFF04131A)),
      side: const BorderSide(color: NeonColors.textSecondary, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? NeonColors.cyan : NeonColors.textSecondary),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? NeonColors.cyan.withValues(alpha: 0.2) : NeonColors.surfaceHigh),
        foregroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? NeonColors.cyan : NeonColors.textSecondary),
        side: WidgetStateProperty.resolveWith((s) =>
            BorderSide(color: s.contains(WidgetState.selected) ? NeonColors.cyan : NeonColors.border)),
        shape: WidgetStateProperty.all(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: NeonColors.cyan,
      foregroundColor: const Color(0xFF04131A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: NeonColors.cyan,
      linearTrackColor: NeonColors.surfaceBright,
    ),
    dividerTheme: const DividerThemeData(
      color: Color(0xFF1A2540),
      thickness: 1,
      space: 1,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: NeonColors.textSecondary,
      textColor: NeonColors.textPrimary,
    ),
  );
}

/// Thẻ kính tối có viền phát sáng neon tinh tế.
class NeonCard extends StatelessWidget {
  final Widget child;
  final Color? accent;
  final bool glow;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? color;

  const NeonCard({
    super.key,
    required this.child,
    this.accent,
    this.glow = false,
    this.margin,
    this.padding,
    this.radius = 16,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = accent != null ? accent!.withValues(alpha: glow ? 0.65 : 0.34) : NeonColors.border;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? (glow && accent != null ? accent!.withValues(alpha: 0.08) : NeonColors.surface),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: glow ? 1.2 : 1),
        boxShadow: glow && accent != null ? neonGlow(accent!, blur: 18, alpha: 0.22) : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: padding != null ? Padding(padding: padding!, child: child) : child,
      ),
    );
  }
}

/// Nhãn trạng thái dạng viên thuốc phát sáng neon.
class NeonBadge extends StatelessWidget {
  final String text;
  final Color color;
  final bool solid;
  final IconData? icon;

  const NeonBadge({
    super.key,
    required this.text,
    required this.color,
    this.solid = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: solid ? color : color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withValues(alpha: solid ? 0.9 : 0.4)),
      boxShadow: solid ? neonGlow(color, blur: 10, alpha: 0.3) : null,
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[
        Icon(icon, size: 12, color: solid ? const Color(0xFF04131A) : color),
        const SizedBox(width: 4),
      ],
      Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: solid ? const Color(0xFF04131A) : color,
          letterSpacing: 0.15,
        ),
      ),
    ]),
  );
}

/// Hộp icon vuông bo tròn với ánh sáng neon nhẹ.
class NeonIconBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final bool glow;

  const NeonIconBox({
    super.key,
    required this.icon,
    required this.color,
    this.size = 42,
    this.iconSize = 22,
    this.glow = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: glow ? 0.2 : 0.12),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: color.withValues(alpha: glow ? 0.65 : 0.3)),
      boxShadow: glow ? neonGlow(color, blur: 12, alpha: 0.28) : null,
    ),
    child: Icon(icon, color: color, size: iconSize),
  );
}

/// Tiêu đề nhóm có thanh dọc neon nhỏ bên trái.
class NeonSectionHeader extends StatelessWidget {
  final String title;
  final Color color;
  final EdgeInsetsGeometry padding;
  final Widget? trailing;

  const NeonSectionHeader({
    super.key,
    required this.title,
    this.color = NeonColors.cyan,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 8),
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(children: [
      Container(
        width: 3,
        height: 14,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
          boxShadow: neonGlow(color, blur: 8, alpha: 0.65),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ),
      ?trailing,
    ]),
  );
}
