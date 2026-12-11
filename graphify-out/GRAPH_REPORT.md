# Graph Report - wifiMasterz  (2026-12-11)

## Corpus Check
- 55 files · ~42,232 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 43 file(s) not represented in the graph (top: .xml 14, (none) 6, .plist 4)

## Summary
- 1100 nodes · 1703 edges · 51 communities (35 shown, 16 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 22 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `59036692`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- WifiBridge
- WifiStore.kt
- wifi.dart
- history_page.dart
- password_test.dart
- SmartWifi.kt
- nearby_page.dart
- main.dart
- .handle
- wifi_qr.dart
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
- PasswordTester.kt
- backend.dart
- package:flutter/material.dart
- community_sheet.dart
- share_page.dart
- State
- l10n.dart
- password_book.dart
- places.dart
- MaterialPageRoute
- BackendException
- _HomeState
- MapPage
- Gate

## God Nodes (most connected - your core abstractions)
1. `WifiStore` - 27 edges
2. `WifiBridge` - 25 edges
3. `MainActivity` - 19 edges
4. `PasswordTester` - 18 edges
5. `WifiMonitor` - 16 edges
6. `SmartWifi` - 14 edges
7. `Advisor` - 11 edges
8. `ImportProvider` - 10 edges
9. `AdvisorTest` - 10 edges
10. `MonitorService` - 9 edges

## Surprising Connections (you probably didn't know these)
- `SmartWifi` --calls--> `Advisor`  [INFERRED]
  android/app/src/main/kotlin/com/wifimaster/wifi_master/SmartWifi.kt → android/app/src/main/kotlin/com/wifimaster/wifi_master/SmartLogic.kt
- `FakeMap` --implements--> `MapHandle`  [EXTRACTED]
  test/app_test.dart → lib/wifi_map.dart

## Import Cycles
- None detected.

## Communities (51 total, 16 thin omitted)

### Community 0 - "WifiBridge"
Cohesion: 0.06
Nodes (14): CoreLocation, Flutter, AppDelegate, Wifi, WifiBridge, .allowed, .locale, WifiStore (+6 more)

### Community 2 - "wifi.dart"
Cohesion: 0.02
Nodes (78): accuracy, address, Api, Area, cancelPasswordTest, _ch, changes, clearAllPasswordCache (+70 more)

### Community 3 - "history_page.dart"
Cohesion: 0.06
Nodes (34): _ask, _card, connected, _copyName, _copyPassword, createState, _ctl, current (+26 more)

### Community 4 - "password_test.dart"
Cohesion: 0.12
Nodes (16): build, _cancel, _cancelling, createState, _done, _error, _found, initState (+8 more)

### Community 5 - "SmartWifi.kt"
Cohesion: 0.08
Nodes (5): MonitorService, Prefs, SmartWifi, BroadcastReceiver, Runnable

### Community 6 - "nearby_page.dart"
Cohesion: 0.06
Nodes (34): active, _android, _badge, build, _busy, _canScan, _connect, _connectViaSystem (+26 more)

### Community 7 - "main.dart"
Cohesion: 0.06
Nodes (28): action, _changed, createState, didChangeAppLifecycleState, dispose, _grant, _here, _hereAt (+20 more)

### Community 8 - ".handle"
Cohesion: 0.05
Nodes (8): MainActivity, StreamHandler, StreamHandler, BroadcastReceiver, Pending, WifiMonitor, NetworkCallback, NetworkCallback

### Community 9 - "wifi_qr.dart"
Cohesion: 0.12
Nodes (11): build, code, data, esc, image, paint, password, _QrPainter (+3 more)

### Community 10 - "pubspec.yaml"
Cohesion: 0.08
Nodes (23): dependencies, flutter, flutter_localizations, flutter_secure_storage, google_sign_in, http, maplibre_gl, qr (+15 more)

### Community 11 - "route_bar.dart"
Cohesion: 0.08
Nodes (21): address, addressLoading, _anim, arrived, build, _button, _chip, connected (+13 more)

### Community 12 - "Advisor"
Cohesion: 0.15
Nodes (13): Action, Advisor, Ap, None, Notify, Priority, BALANCED, SPEED (+5 more)

### Community 14 - "account.dart"
Cohesion: 0.10
Nodes (18): AccountButton, AccountPage, AccountSection, _Avatar, build, _busy, createState, _openAccount (+10 more)

### Community 24 - "map_page.dart"
Cohesion: 0.05
Nodes (33): _address, _addressLoading, build, _choose, _clear, createState, _credit, _creditTimer (+25 more)

### Community 25 - "app_test.dart"
Cohesion: 0.09
Nodes (6): call, fit, fits, main, moveTo, view

### Community 26 - "passwords_page.dart"
Cohesion: 0.13
Nodes (11): _add, build, _commonTile, _copyText, createState, _custom, _customTile, _header (+3 more)

### Community 27 - "settings_page.dart"
Cohesion: 0.14
Nodes (9): createState, didChangeAppLifecycleState, dispose, _header, initState, _language, _load, _s (+1 more)

### Community 28 - "wifi_map.dart"
Cohesion: 0.04
Nodes (48): _addImages, _applyTheme, _brightness, _bubble, build, buildStyle, _collection, _colors (+40 more)

### Community 29 - "map_demo.dart"
Cohesion: 0.18
Nodes (6): count, main, mode, setPassword, theme, wifis

### Community 31 - "routes.dart"
Cohesion: 0.07
Nodes (26): _ask, _busy, client, costing, decodePolyline6, footWithin, gap, _host (+18 more)

### Community 33 - "MapHandle"
Cohesion: 0.50
Nodes (4): MapHandle, WifiMap, _WifiMapState, FakeMap

### Community 34 - "auth.dart"
Cohesion: 0.09
Nodes (18): authConfigured, AuthState, authToken, _backend, _google, initAuth, _initGoogle, _kToken (+10 more)

### Community 35 - "sharing.dart"
Cohesion: 0.05
Nodes (38): area, _areaSeq, _backend, _cache, canShare, community, communityWifis, confirmShared (+30 more)

### Community 36 - "fake_wifi.dart"
Cohesion: 0.29
Nodes (4): fake, g, hubs, r

### Community 37 - "PasswordTester.kt"
Cohesion: 0.05
Nodes (20): Attempt, MATCHED, UNSUPPORTED, WRONG_CONFIRMED, WRONG_INCONCLUSIVE, PasswordTester, BroadcastReceiver, Probe (+12 more)

### Community 38 - "backend.dart"
Cohesion: 0.05
Nodes (35): addSamplePassword, _auth, authGoogle, BackendApi, BackendAuthResult, _client, confirm, _decode (+27 more)

### Community 39 - "package:flutter/material.dart"
Cohesion: 0.17
Nodes (7): MapView, here, main, mode, theme, view, wifis

### Community 40 - "community_sheet.dart"
Cohesion: 0.12
Nodes (12): build, CommunityCard, _CommunityCardState, _confirm, _connect, _copy, createState, _password (+4 more)

### Community 41 - "share_page.dart"
Cohesion: 0.11
Nodes (16): build, _busy, createState, initState, _load, _match, _page, _password (+8 more)

### Community 42 - "State"
Cohesion: 0.20
Nodes (12): SignInPrompt, _SignInPromptState, HistoryPage, _HistoryPageState, PasswordDialog, _PasswordDialogState, WifiCard, _WifiCardState (+4 more)

### Community 43 - "l10n.dart"
Cohesion: 0.20
Nodes (7): c, containsKey, language, languages, s, tr, translations

### Community 44 - "password_book.dart"
Cohesion: 0.11
Nodes (15): addSamplePassword, _backend, commonPasswords, isKnownSample, _kCommonKey, _kKey, local, next (+7 more)

### Community 45 - "places.dart"
Cohesion: 0.13
Nodes (9): _cache, client, detailed, find, gap, _key, _nextSlot, of (+1 more)

### Community 46 - "MaterialPageRoute"
Cohesion: 0.50
Nodes (3): build, build, build

### Community 48 - "_HomeState"
Cohesion: 0.40
Nodes (4): Home, _HomeState, SettingsPage, _SettingsPageState

## Knowledge Gaps
- **536 isolated node(s):** `MATCHED`, `WRONG`, `UNSUPPORTED`, `SKIPPED`, `ERROR` (+531 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 682 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **16 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Position` connect `routes.dart` to `wifi.dart`, `history_page.dart`, `main.dart`, `map_page.dart`, `wifi_map.dart`?**
  _High betweenness centrality (0.021) - this node is a cross-community bridge._
- **What connects `MATCHED`, `WRONG`, `UNSUPPORTED` to the rest of the system?**
  _536 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `WifiBridge` be split into smaller, more focused modules?**
  _Cohesion score 0.05593220338983051 - nodes in this community are weakly interconnected._
- **Should `WifiStore.kt` be split into smaller, more focused modules?**
  _Cohesion score 0.07973421926910298 - nodes in this community are weakly interconnected._
- **Should `wifi.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.023809523809523808 - nodes in this community are weakly interconnected._
- **Should `history_page.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.05555555555555555 - nodes in this community are weakly interconnected._
- **Should `password_test.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.11764705882352941 - nodes in this community are weakly interconnected._