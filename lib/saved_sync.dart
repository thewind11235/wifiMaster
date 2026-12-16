import 'auth.dart';
import 'backend.dart';
import 'wifi.dart';

/// Backup of the user's own saved networks (wifi.db) to their account, so a
/// reinstall or data loss can be restored. Union/merge and never destructive:
/// the local rows are pushed up, then the server's merged list is imported back
/// so a network another device (or the web) backed up reappears here. The
/// server keeps every network it has ever seen for the account and never drops
/// one because a device's list is short, so this cannot wipe the backup.
///
/// All of it is a no-op when signed out or offline; it simply tries again the
/// next time (launch, sign-in, resume, or leaving the app). Android only — the
/// native export/import channel methods exist there.
final _backend = BackendApi();

bool _running = false;

/// Push local saved networks to the account, then import the merged list back.
Future<void> syncSavedNetworks() async {
  final token = authToken;
  if (token == null || _running) return;
  _running = true;
  try {
    final local = await Api.exportNetworks();
    final merged = await _backend.pushSavedNetworks(token, local);
    if (merged.isNotEmpty) await Api.importNetworks(merged);
  } catch (_) {
    // Offline / auth / not-Android: keep local as-is and retry next time.
  } finally {
    _running = false;
  }
}

/// Push-only: back up the current local networks without importing anything
/// back. Used when the app goes to the background, so the latest edits are
/// saved without the extra redraw a merge-import would cause.
Future<void> backupSavedNetworks() async {
  final token = authToken;
  if (token == null) return;
  try {
    await _backend.pushSavedNetworks(token, await Api.exportNetworks());
  } catch (_) {
    // Best effort.
  }
}
