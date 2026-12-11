import 'package:flutter/material.dart';

import 'auth.dart';
import 'l10n.dart';

/// Account row for the Settings page: sign in / show profile / sign out.
class AccountSection extends StatelessWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AuthState>(
      valueListenable: authState,
      builder: (context, s, _) {
        if (!authConfigured) {
          return ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(tr('Đăng nhập Google chưa được cấu hình.')),
          );
        }
        final u = s.user;
        if (u == null) {
          return ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(tr('Đăng nhập bằng Google')),
            subtitle: Text(tr('Đăng nhập để đồng bộ và chia sẻ Wi-Fi.')),
            onTap: () async {
              final ok = await signIn();
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(tr('Đăng nhập thất bại'))));
              }
            },
          );
        }
        return ListTile(
          leading: CircleAvatar(
            backgroundImage: u.photoUrl != null ? NetworkImage(u.photoUrl!) : null,
            child: u.photoUrl == null ? const Icon(Icons.person) : null,
          ),
          title: Text(u.displayName ?? u.email ?? ''),
          subtitle: u.email != null ? Text(u.email!) : null,
          trailing: TextButton(
            onPressed: signOut,
            child: Text(tr('Đăng xuất')),
          ),
        );
      },
    );
  }
}
