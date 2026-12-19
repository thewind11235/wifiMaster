# Graph Report - wifiMasterz  (2026-12-19)

## Corpus Check
- 75 files · ~66,889 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 53 file(s) not represented in the graph (top: .xml 24, (none) 6, .plist 4)

## Summary
- 1566 nodes · 2599 edges · 68 communities (41 shown, 27 thin omitted)
- Extraction: 98% EXTRACTED · 2% INFERRED · 0% AMBIGUOUS · INFERRED: 44 edges (avg confidence: 0.87)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `ebd5a1a2`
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
- PairA11yService
- backend.dart
- package:flutter/material.dart
- community_sheet.dart
- share_page.dart
- State
- l10n.dart
- password_book.dart
- package:flutter/services.dart
- WifiJoiner.kt
- NetInfo.kt
- wifi_qr.dart
- dev_page.dart
- LocalAdb.kt
- wifi.dart
- Helper
- .send
- neon_theme.dart
- .prefs
- Helper.kt
- Test
- PasswordTester.kt
- .run
- Attempt
- DevService
- .watch
- Status
- MapPage
- AGENTS.md

## God Nodes (most connected - your core abstractions)
1. `WifiStore` - 32 edges
2. `PairA11yService` - 28 edges
3. `PasswordTester` - 25 edges
4. `WifiBridge` - 25 edges
5. `Helper` - 23 edges
6. `MainActivity` - 17 edges
7. `WifiMonitor` - 17 edges
8. `SmartWifi` - 14 edges
9. `DevService` - 14 edges
10. `devStatus()` - 14 edges

## Surprising Connections (you probably didn't know these)
- `5. Thứ tự làm đề xuất` --references--> `ShellDump`  [INFERRED]
  docs/devswitch-shizuku-handoff.md → android/app/src/main/kotlin/com/wifimaster/wifi_master/ShellImport.kt
- `Mục tiêu` --references--> `ShellDump`  [INFERRED]
  docs/devswitch-shizuku-handoff.md → android/app/src/main/kotlin/com/wifimaster/wifi_master/ShellImport.kt
- `Cách tích hợp vào wifiMaster (không dùng app Shizuku)` --references--> `ShellDump`  [INFERRED]
  docs/devswitch-shizuku-handoff.md → android/app/src/main/kotlin/com/wifimaster/wifi_master/ShellImport.kt
- `SmartWifi` --calls--> `Advisor`  [INFERRED]
  android/app/src/main/kotlin/com/wifimaster/wifi_master/SmartWifi.kt → android/app/src/main/kotlin/com/wifimaster/wifi_master/SmartLogic.kt
- `FakeMap` --implements--> `MapHandle`  [EXTRACTED]
  test/app_test.dart → lib/wifi_map.dart

## Import Cycles
- None detected.

## Communities (68 total, 27 thin omitted)

### Community 0 - "WifiBridge"
Cohesion: 0.06
Nodes (14): CoreLocation, Flutter, AppDelegate, Wifi, WifiBridge, .allowed, .locale, WifiStore (+6 more)

### Community 2 - "wifi.dart"
Cohesion: 0.02
Nodes (96): accuracy, address, Api, Area, batteryUnrestricted, cancelPasswordTest, _ch, changes (+88 more)

### Community 3 - "history_page.dart"
Cohesion: 0.04
Nodes (44): accent, _ask, _card, color, connected, _copyName, _copyPassword, createState (+36 more)

### Community 4 - "scan_page.dart"
Cohesion: 0.06
Nodes (31): build, _cancelling, _counts, createState, _ctrl, dispose, _doneBody, _error (+23 more)

### Community 5 - "SmartWifi.kt"
Cohesion: 0.06
Nodes (6): MonitorService, set, Prefs, SmartWifi, BroadcastReceiver, Runnable

### Community 6 - "nearby_page.dart"
Cohesion: 0.07
Nodes (28): active, _android, build, _busy, _canScan, _connect, _connectViaSystem, createState (+20 more)

### Community 7 - "main.dart"
Cohesion: 0.06
Nodes (27): action, _changed, createState, didChangeAppLifecycleState, dispose, _grant, _here, _hereAt (+19 more)

### Community 8 - ".handle"
Cohesion: 0.06
Nodes (9): MainActivity, StreamHandler, StreamHandler, BroadcastReceiver, done(), Pending, WifiMonitor, NetworkCallback (+1 more)

### Community 10 - "pubspec.yaml"
Cohesion: 0.08
Nodes (23): dependencies, flutter, flutter_localizations, flutter_secure_storage, google_sign_in, http, maplibre_gl, qr (+15 more)

### Community 11 - "route_bar.dart"
Cohesion: 0.08
Nodes (19): address, addressLoading, _anim, arrived, build, _button, _chip, connected (+11 more)

### Community 12 - "Advisor"
Cohesion: 0.13
Nodes (13): Action, Advisor, Ap, None, Notify, Priority, BALANCED, SPEED (+5 more)

### Community 14 - "account.dart"
Cohesion: 0.08
Nodes (23): AccountButton, AccountPage, AccountSection, _Avatar, build, _busy, createState, _openAccount (+15 more)

### Community 24 - "map_page.dart"
Cohesion: 0.05
Nodes (33): _address, _addressLoading, build, _choose, _clear, createState, _credit, _creditTimer (+25 more)

### Community 25 - "app_test.dart"
Cohesion: 0.07
Nodes (9): BackendException, call, emitTest, fit, fits, main, moveTo, view (+1 more)

### Community 26 - "passwords_page.dart"
Cohesion: 0.11
Nodes (16): _add, build, _byCount, _commonTile, _copyText, _countBadge, _counts, createState (+8 more)

### Community 27 - "settings_page.dart"
Cohesion: 0.10
Nodes (13): build, build, _openScan, build, createState, didChangeAppLifecycleState, dispose, _header (+5 more)

### Community 28 - "wifi_map.dart"
Cohesion: 0.03
Nodes (54): _addImages, _applyTheme, _brightness, _bubble, build, buildStyle, _collection, _colors (+46 more)

### Community 29 - "map_demo.dart"
Cohesion: 0.18
Nodes (6): count, main, mode, setPassword, theme, wifis

### Community 31 - "routes.dart"
Cohesion: 0.05
Nodes (35): _cache, client, detailed, find, gap, _key, _nextSlot, of (+27 more)

### Community 32 - "ShellImport.kt"
Cohesion: 0.08
Nodes (16): ImportProvider, ShellDump, 1. Quyền nền tảng: `WRITE_SECURE_SETTINGS`, 3. Module trợ năng cài/gỡ được, 4. Shizuku tách từ mã nguồn, chạy trong wifiMaster, 5. Thứ tự làm đề xuất, 6. Tham chiếu nhanh trong DevSwitch, Bàn giao: đưa Dev mode, module trợ năng và Shizuku (tách từ mã nguồn) vào wifiMaster (+8 more)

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

### Community 37 - "PairA11yService"
Cohesion: 0.08
Nodes (3): Bridge, Found, PairA11yService

### Community 38 - "backend.dart"
Cohesion: 0.03
Nodes (55): addSamplePassword, _auth, authGoogle, BackendApi, BackendAuthResult, _client, commonPasswords, confirm (+47 more)

### Community 39 - "package:flutter/material.dart"
Cohesion: 0.17
Nodes (7): MapView, here, main, mode, theme, view, wifis

### Community 40 - "community_sheet.dart"
Cohesion: 0.07
Nodes (26): SharedNetwork, build, CommunityActions, _CommunityActionsState, CommunityCard, _CommunityCardState, _confirm, _connect (+18 more)

### Community 41 - "share_page.dart"
Cohesion: 0.11
Nodes (16): build, _busy, createState, initState, _load, _match, _page, _password (+8 more)

### Community 42 - "State"
Cohesion: 0.14
Nodes (18): SignInPrompt, _SignInPromptState, VoteButtons, _VoteButtonsState, HistoryPage, _HistoryPageState, PasswordDialog, _PasswordDialogState (+10 more)

### Community 43 - "l10n.dart"
Cohesion: 0.20
Nodes (7): c, containsKey, language, languages, s, tr, translations

### Community 44 - "password_book.dart"
Cohesion: 0.10
Nodes (18): addSamplePassword, _backend, builtinCommonPasswords, commonPasswords, isKnownSample, _kCommonKey, _kKey, local (+10 more)

### Community 45 - "package:flutter/services.dart"
Cohesion: 0.20
Nodes (6): _ch, deviceId, _id, _key, _load, _storage

### Community 47 - "NetInfo.kt"
Cohesion: 0.07
Nodes (7): AgentClient, NetInfo, DiscoveryListener, ResolveListener, 2. Dev mode (không Tailscale), Trên máy tính: dùng lại `adbt-agent`, Trên điện thoại

### Community 48 - "wifi_qr.dart"
Cohesion: 0.11
Nodes (13): build, code, data, esc, image, paint, password, _QrPainter (+5 more)

### Community 49 - "dev_page.dart"
Cohesion: 0.07
Nodes (29): _agent, _b, build, _call, _card, _conflicts, createState, data (+21 more)

### Community 51 - "wifi.dart"
Cohesion: 0.22
Nodes (5): _backend, backupSavedNetworks, _running, syncSavedNetworks, token

### Community 53 - ".send"
Cohesion: 0.26
Nodes (4): AutoPair, Target, COMPUTER, SELF

### Community 54 - "neon_theme.dart"
Cohesion: 0.05
Nodes (33): accent, amber, bg, border, build, buildNeonTheme, child, color (+25 more)

### Community 60 - "Attempt"
Cohesion: 0.18
Nodes (9): Attempt, MATCHED, UNSUPPORTED, WRONG_CONFIRMED, WRONG_INCONCLUSIVE, Probe, MATCHED, TIMEOUT (+1 more)

### Community 63 - "Status"
Cohesion: 0.29
Nodes (7): Result, Status, ERROR, MATCHED, SKIPPED, UNSUPPORTED, WRONG

## Knowledge Gaps
- **697 isolated node(s):** `MATCHED`, `WRONG`, `UNSUPPORTED`, `SKIPPED`, `ERROR` (+692 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 916 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **27 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `PasswordTester` connect `PasswordTester` to `.handle`, `Test`, `PasswordTester.kt`, `Attempt`, `Status`?**
  _High betweenness centrality (0.062) - this node is a cross-community bridge._
- **What connects `MATCHED`, `WRONG`, `UNSUPPORTED` to the rest of the system?**
  _697 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `WifiBridge` be split into smaller, more focused modules?**
  _Cohesion score 0.05727644652250146 - nodes in this community are weakly interconnected._
- **Why does `LocalAdb` connect `LocalAdb.kt` to `.run`, `.prefs`, `NetInfo.kt`?**
  _High betweenness centrality (0.055) - this node is a cross-community bridge._
- **Should `WifiStore.kt` be split into smaller, more focused modules?**
  _Cohesion score 0.07678075855689177 - nodes in this community are weakly interconnected._
- **Why does `WifiBridge` connect `WifiBridge` to `SmartWifi.kt`?**
  _High betweenness centrality (0.053) - this node is a cross-community bridge._
- **Should `wifi.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.01904761904761905 - nodes in this community are weakly interconnected._