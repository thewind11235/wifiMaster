import 'package:flutter/material.dart';

import 'dart:async';

import 'auth.dart';
import 'l10n.dart';
import 'neon_theme.dart';
import 'password_book.dart';
import 'main.dart';
import 'saved_sync.dart';
import 'share_page.dart';

/// Mở hộp đăng nhập Google và báo kết quả; true nếu đã đăng nhập.
Future<bool> signInFrom(BuildContext context) async {
  final r = await signIn();
  if (r == SignInResult.ok) {
    unawaited(syncPasswordBook());
    unawaited(syncSavedNetworks());
  }
  if (context.mounted) {
    final text = switch (r) {
      SignInResult.ok => null,
      SignInResult.cancelled => tr('Chưa đăng nhập xong'),
      SignInResult.unavailable => tr('Đăng nhập Google chưa được cấu hình.'),
      SignInResult.failed => tr('Đăng nhập thất bại'),
    };
    if (text != null) toast(context, text);
  }
  return r == SignInResult.ok;
}

class _Avatar extends StatelessWidget {
  final String? url;
  final double radius;
  const _Avatar(this.url, {this.radius = 20});

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    foregroundImage: url != null ? NetworkImage(url!) : null,
    onForegroundImageError: url != null ? (_, _) {} : null, // mất mạng: hiện biểu tượng
    child: Icon(Icons.person, size: radius),
  );
}

void _openAccount(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountPage()));

/// Nút trên thanh đầu: ảnh đại diện, hoặc biểu tượng đăng nhập.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: authState,
    builder: (context, s, _) => IconButton(
      tooltip: tr('Tài khoản'),
      icon: s.signedIn ? _Avatar(s.user!.photoUrl, radius: 13) : const Icon(Icons.account_circle_outlined),
      onPressed: () => _openAccount(context),
    ),
  );
}

/// Dòng tài khoản trong trang Cài đặt.
class AccountSection extends StatelessWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: authState,
    builder: (context, s, _) {
      final u = s.user;
      return ListTile(
        leading: u == null ? const Icon(Icons.account_circle_outlined) : _Avatar(u.photoUrl),
        title: Text(u == null ? tr('Đăng ký hoặc đăng nhập') : u.displayName ?? u.email ?? ''),
        subtitle: Text(u == null ? tr('Đăng nhập để đồng bộ và chia sẻ Wi-Fi.') : u.email ?? ''),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openAccount(context),
      );
    },
  );
}

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Tài khoản'))),
    body: ValueListenableBuilder(
      valueListenable: authState,
      builder: (context, s, _) {
        final u = s.user;
        if (u == null) return const SignInPrompt();
        return ListView(padding: const EdgeInsets.all(16), children: [
          NeonCard(
            accent: NeonColors.cyan,
            glow: true,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: NeonColors.cyan, width: 2),
                  boxShadow: neonGlow(NeonColors.cyan, blur: 18, alpha: 0.35),
                ),
                child: _Avatar(u.photoUrl, radius: 40),
              ),
              const SizedBox(height: 14),
              if (u.displayName != null)
                Text(u.displayName!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              if (u.email != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(u.email!, textAlign: TextAlign.center, style: const TextStyle(color: NeonColors.textSecondary)),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          NeonCard(
            child: Column(children: [
              ListTile(
                leading: const NeonIconBox(icon: Icons.public, color: NeonColors.purple, size: 38, iconSize: 20),
                title: Text(tr('Chọn mạng để chia sẻ'), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(tr('Đưa Wi-Fi bạn chọn lên bản đồ chung.'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded, color: NeonColors.purple),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SharePage())),
              ),
              const Divider(indent: 16, endIndent: 16),
              const ListTile(
                leading: NeonIconBox(icon: Icons.logout_rounded, color: NeonColors.red, size: 38, iconSize: 20),
                title: _SignOutLabel(),
                onTap: signOut,
              ),
            ]),
          ),
        ]);
      },
    ),
  );
}

class _SignOutLabel extends StatelessWidget {
  const _SignOutLabel();
  @override
  Widget build(BuildContext context) => Text(tr('Đăng xuất'));
}

/// Mời đăng ký / đăng nhập. Với Google hai việc là một: lần đầu thì backend tạo tài khoản.
class SignInPrompt extends StatefulWidget {
  const SignInPrompt({super.key});
  @override
  State<SignInPrompt> createState() => _SignInPromptState();
}

class _SignInPromptState extends State<SignInPrompt> {
  bool _busy = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    await signInFrom(context);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: NeonCard(
        accent: NeonColors.cyan,
        glow: true,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: NeonColors.cyan.withValues(alpha: 0.7), width: 1.5),
              boxShadow: neonGlow(NeonColors.cyan, blur: 24, alpha: 0.35),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset('assets/logo.png', width: 72, height: 72),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            tr('Đăng ký hoặc đăng nhập'),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            authConfigured
                ? tr('Bạn cần đăng nhập để dùng wifiMaster. Lần đầu đăng nhập, tài khoản được tạo tự động.')
                : tr('Đăng nhập Google chưa được cấu hình.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: NeonColors.textSecondary, height: 1.45),
          ),
          const SizedBox(height: 26),
          if (authConfigured)
            SizedBox(
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _busy ? null : neonPrimaryGradient,
                  color: _busy ? NeonColors.surfaceBright : null,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: _busy ? null : neonGlow(NeonColors.cyan, blur: 16, alpha: 0.32),
                ),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _signIn,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: const Color(0xFF04131A),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: _busy
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.login),
                  label: Text(tr('Tiếp tục với Google')),
                ),
              ),
            ),
        ]),
      ),
    ),
  );
}
