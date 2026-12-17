# Graph Report - wifiMasterz  (2026-12-17)

## Corpus Check
- 59 files · ~52,927 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 48 file(s) not represented in the graph (top: .xml 19, (none) 6, .plist 4)

## Summary
- 1280 nodes · 1942 edges · 53 communities (38 shown, 15 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 25 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `56380d73`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- WifiBridge
- WifiStore.kt
- wifi.dart
- history_page.dart
- scan_page.dart
- SmartWifi.kt
- nearby_page.dart
- main.dart
- .handle
- PasswordTester
- pubspec.yaml
- route_bar.dart
- Advisor
- draw
- account.dart
- CLAUDE.md
- import_saved_wifi.sh
- LaunchImage.imageset/README.md
- README.md
- map_page.dart
- app_test.dart
- passwords_page.dart
- settings_page.dart
- wifi_map.dart
- map_demo.dart
- routes.dart
- ShellImport.kt
- MapHandle
- auth.dart
- sharing.dart
- fake_wifi.dart
- MapPage
- backend.dart
- package:flutter/material.dart
- community_sheet.dart
- share_page.dart
- State
- l10n.dart
- password_book.dart
- package:flutter/services.dart
- ScanService.kt
- BackendException
- wifi_qr.dart
- StatelessWidget
- wifi.dart
- neon_theme.dart
- MaterialPageRoute

## God Nodes (most connected - your core abstractions)
1. `WifiStore` - 30 edges
2. `PasswordTester` - 25 edges
3. `WifiBridge` - 25 edges
4. `MainActivity` - 16 edges
5. `WifiMonitor` - 16 edges
6. `SmartWifi` - 14 edges
7. `Advisor` - 11 edges
8. `ImportProvider` - 10 edges
9. `AdvisorTest` - 10 edges
10. `PasswordTesterTest` - 10 edges

## Surprising Connections (you probably didn't know these)
- `SmartWifi` --calls--> `Advisor`  [INFERRED]
  android/app/src/main/kotlin/com/wifimaster/wifi_master/SmartWifi.kt → android/app/src/main/kotlin/com/wifimaster/wifi_master/SmartLogic.kt
- `FakeMap` --implements--> `MapHandle`  [EXTRACTED]
  test/app_test.dart → lib/wifi_map.dart
- `done()` --references--> `PasswordTester`  [EXTRACTED]
  android/app/src/main/kotlin/com/wifimaster/wifi_master/ScanService.kt → android/app/src/main/kotlin/com/wifimaster/wifi_master/PasswordTester.kt

## Import Cycles
- None detected.

## Communities (53 total, 15 thin omitted)

### Community 0 - "WifiBridge"
Cohesion: 0.06
Nodes (14): CoreLocation, Flutter, AppDelegate, Wifi, WifiBridge, .allowed, .locale, WifiStore (+6 more)

### Community 2 - "wifi.dart"
Cohesion: 0.02
Nodes (94): accuracy, address, Api, Area, batteryUnrestricted, cancelPasswordTest, _ch, changes (+86 more)

### Community 3 - "history_page.dart"
Cohesion: 0.04
Nodes (44): accent, _ask, _card, color, connected, _copyName, _copyPassword, createState (+36 more)

### Community 4 - "scan_page.dart"
Cohesion: 0.06
Nodes (31): build, _cancelling, _counts, createState, _ctrl, dispose, _doneBody, _error (+23 more)

### Community 5 - "SmartWifi.kt"
Cohesion: 0.12
Nodes (4): Prefs, SmartWifi, BroadcastReceiver, Runnable

### Community 6 - "nearby_page.dart"
Cohesion: 0.07
Nodes (28): active, _android, build, _busy, _canScan, _connect, _connectViaSystem, createState (+20 more)

### Community 7 - "main.dart"
Cohesion: 0.06
Nodes (27): action, _changed, createState, didChangeAppLifecycleState, dispose, _grant, _here, _hereAt (+19 more)

### Community 8 - ".handle"
Cohesion: 0.05
Nodes (9): MainActivity, StreamHandler, StreamHandler, BroadcastReceiver, done(), Pending, WifiMonitor, NetworkCallback (+1 more)

### Community 9 - "PasswordTester"
Cohesion: 0.06
Nodes (18): Attempt, MATCHED, UNSUPPORTED, WRONG_CONFIRMED, WRONG_INCONCLUSIVE, PasswordTester, Probe, MATCHED (+10 more)

### Community 10 - "pubspec.yaml"
Cohesion: 0.08
Nodes (23): dependencies, flutter, flutter_localizations, flutter_secure_storage, google_sign_in, http, maplibre_gl, qr (+15 more)

### Community 11 - "route_bar.dart"
Cohesion: 0.07
Nodes (21): address, addressLoading, _anim, arrived, build, _button, _chip, connected (+13 more)

### Community 12 - "Advisor"
Cohesion: 0.15
Nodes (13): Action, Advisor, Ap, None, Notify, Priority, BALANCED, SPEED (+5 more)

### Community 14 - "account.dart"
Cohesion: 0.14
Nodes (10): build, _busy, createState, _openAccount, r, radius, _signIn, signInFrom (+2 more)

### Community 24 - "map_page.dart"
Cohesion: 0.05
Nodes (33): _address, _addressLoading, build, _choose, _clear, createState, _credit, _creditTimer (+25 more)

### Community 25 - "app_test.dart"
Cohesion: 0.08
Nodes (8): call, emitTest, fit, fits, main, moveTo, view, wpa

### Community 26 - "passwords_page.dart"
Cohesion: 0.11
Nodes (16): _add, build, _byCount, _commonTile, _copyText, _countBadge, _counts, createState (+8 more)

### Community 27 - "settings_page.dart"
Cohesion: 0.13
Nodes (9): createState, didChangeAppLifecycleState, dispose, _header, initState, _language, _load, _s (+1 more)

### Community 28 - "wifi_map.dart"
Cohesion: 0.03
Nodes (54): _addImages, _applyTheme, _brightness, _bubble, build, buildStyle, _collection, _colors (+46 more)

### Community 29 - "map_demo.dart"
Cohesion: 0.18
Nodes (6): count, main, mode, setPassword, theme, wifis

### Community 31 - "routes.dart"
Cohesion: 0.05
Nodes (35): _cache, client, detailed, find, gap, _key, _nextSlot, of (+27 more)

### Community 33 - "MapHandle"
Cohesion: 0.50
Nodes (4): MapHandle, WifiMap, _WifiMapState, FakeMap

### Community 34 - "auth.dart"
Cohesion: 0.09
Nodes (18): authConfigured, AuthState, authToken, _backend, _google, initAuth, _initGoogle, _kToken (+10 more)

### Community 35 - "sharing.dart"
Cohesion: 0.04
Nodes (45): area, _areaSeq, _backend, best, bestD, _cache, canShare, community (+37 more)

### Community 36 - "fake_wifi.dart"
Cohesion: 0.29
Nodes (4): fake, g, hubs, r

### Community 38 - "backend.dart"
Cohesion: 0.03
Nodes (55): addSamplePassword, _auth, authGoogle, BackendApi, BackendAuthResult, _client, commonPasswords, confirm (+47 more)

### Community 39 - "package:flutter/material.dart"
Cohesion: 0.17
Nodes (7): MapView, here, main, mode, theme, view, wifis

### Community 40 - "community_sheet.dart"
Cohesion: 0.08
Nodes (24): SharedNetwork, build, CommunityCard, _CommunityCardState, _confirm, _connect, _copy, createState (+16 more)

### Community 41 - "share_page.dart"
Cohesion: 0.11
Nodes (16): build, _busy, createState, initState, _load, _match, _page, _password (+8 more)

### Community 42 - "State"
Cohesion: 0.14
Nodes (18): SignInPrompt, _SignInPromptState, CommunityActions, _CommunityActionsState, VoteButtons, _VoteButtonsState, HistoryPage, _HistoryPageState (+10 more)

### Community 43 - "l10n.dart"
Cohesion: 0.20
Nodes (7): c, containsKey, language, languages, s, tr, translations

### Community 44 - "password_book.dart"
Cohesion: 0.11
Nodes (18): addSamplePassword, _backend, builtinCommonPasswords, commonPasswords, isKnownSample, _kCommonKey, _kKey, local (+10 more)

### Community 45 - "package:flutter/services.dart"
Cohesion: 0.20
Nodes (6): _ch, deviceId, _id, _key, _load, _storage

### Community 46 - "ScanService.kt"
Cohesion: 0.06
Nodes (4): MonitorService, BroadcastReceiver, set, WifiJoiner

### Community 48 - "wifi_qr.dart"
Cohesion: 0.11
Nodes (12): build, code, data, esc, image, paint, password, _QrPainter (+4 more)

### Community 49 - "StatelessWidget"
Cohesion: 0.13
Nodes (14): AccountButton, AccountPage, AccountSection, _Avatar, _StatChip, _ToolbarIconBtn, App, _Notice (+6 more)

### Community 51 - "wifi.dart"
Cohesion: 0.22
Nodes (5): _backend, backupSavedNetworks, _running, syncSavedNetworks, token

### Community 54 - "neon_theme.dart"
Cohesion: 0.05
Nodes (33): accent, amber, bg, border, build, buildNeonTheme, child, color (+25 more)

### Community 58 - "MaterialPageRoute"
Cohesion: 0.40
Nodes (4): build, build, _openScan, build

## Knowledge Gaps
- **668 isolated node(s):** `MATCHED`, `WRONG`, `UNSUPPORTED`, `SKIPPED`, `ERROR` (+663 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 835 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **15 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `SharedNetwork` connect `community_sheet.dart` to `wifi.dart`, `sharing.dart`, `backend.dart`?**
  _High betweenness centrality (0.022) - this node is a cross-community bridge._
- **What connects `MATCHED`, `WRONG`, `UNSUPPORTED` to the rest of the system?**
  _668 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `WifiBridge` be split into smaller, more focused modules?**
  _Cohesion score 0.05593220338983051 - nodes in this community are weakly interconnected._
- **Why does `PasswordTester` connect `PasswordTester` to `.handle`, `ScanService.kt`?**
  _High betweenness centrality (0.016) - this node is a cross-community bridge._
- **Should `WifiStore.kt` be split into smaller, more focused modules?**
  _Cohesion score 0.07729468599033816 - nodes in this community are weakly interconnected._
- **Should `wifi.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.019417475728155338 - nodes in this community are weakly interconnected._
- **Should `history_page.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.043478260869565216 - nodes in this community are weakly interconnected._