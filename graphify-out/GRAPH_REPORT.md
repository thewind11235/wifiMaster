# Graph Report - wifiMasterz  (2026-12-14)

## Corpus Check
- 56 files · ~46,809 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 43 file(s) not represented in the graph (top: .xml 14, (none) 6, .plist 4)

## Summary
- 1179 nodes · 1806 edges · 50 communities (36 shown, 14 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 22 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `4ae3ab2b`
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
- package:flutter/services.dart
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
- PasswordTester.kt
- BackendException
- wifi_qr.dart
- places.dart
- MaterialPageRoute

## God Nodes (most connected - your core abstractions)
1. `WifiStore` - 28 edges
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

## Communities (50 total, 14 thin omitted)

### Community 0 - "WifiBridge"
Cohesion: 0.06
Nodes (14): CoreLocation, Flutter, AppDelegate, Wifi, WifiBridge, .allowed, .locale, WifiStore (+6 more)

### Community 2 - "wifi.dart"
Cohesion: 0.02
Nodes (83): accuracy, address, Api, Area, cancelPasswordTest, _ch, changes, clearAllPasswordCache (+75 more)

### Community 3 - "history_page.dart"
Cohesion: 0.05
Nodes (40): _ask, _card, connected, _copyName, _copyPassword, createState, _ctl, current (+32 more)

### Community 4 - "password_test.dart"
Cohesion: 0.11
Nodes (18): build, _cancel, _cancelling, createState, _done, _error, _found, initState (+10 more)

### Community 5 - "SmartWifi.kt"
Cohesion: 0.12
Nodes (4): Prefs, SmartWifi, BroadcastReceiver, Runnable

### Community 6 - "nearby_page.dart"
Cohesion: 0.06
Nodes (34): active, _android, _badge, build, _busy, _canScan, _connect, _connectViaSystem (+26 more)

### Community 7 - "main.dart"
Cohesion: 0.06
Nodes (30): action, _changed, createState, didChangeAppLifecycleState, dispose, Gate, _GateState, _grant (+22 more)

### Community 8 - ".handle"
Cohesion: 0.05
Nodes (8): MainActivity, StreamHandler, StreamHandler, BroadcastReceiver, Pending, WifiMonitor, NetworkCallback, NetworkCallback

### Community 9 - "package:flutter/services.dart"
Cohesion: 0.20
Nodes (6): _ch, deviceId, _id, _key, _load, _storage

### Community 10 - "pubspec.yaml"
Cohesion: 0.08
Nodes (23): dependencies, flutter, flutter_localizations, flutter_secure_storage, google_sign_in, http, maplibre_gl, qr (+15 more)

### Community 11 - "route_bar.dart"
Cohesion: 0.08
Nodes (18): address, addressLoading, _anim, arrived, build, _button, _chip, connected (+10 more)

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
Cohesion: 0.11
Nodes (17): _add, build, _byCount, _commonTile, _copyText, _countBadge, _counts, createState (+9 more)

### Community 27 - "settings_page.dart"
Cohesion: 0.14
Nodes (9): createState, didChangeAppLifecycleState, dispose, _header, initState, _language, _load, _s (+1 more)

### Community 28 - "wifi_map.dart"
Cohesion: 0.03
Nodes (54): _addImages, _applyTheme, _brightness, _bubble, build, buildStyle, _collection, _colors (+46 more)

### Community 29 - "map_demo.dart"
Cohesion: 0.18
Nodes (6): count, main, mode, setPassword, theme, wifis

### Community 31 - "routes.dart"
Cohesion: 0.07
Nodes (27): _ask, _busy, client, costing, decodePolyline6, footWithin, gap, _host (+19 more)

### Community 33 - "MapHandle"
Cohesion: 0.50
Nodes (4): MapHandle, WifiMap, _WifiMapState, FakeMap

### Community 34 - "auth.dart"
Cohesion: 0.09
Nodes (18): authConfigured, AuthState, authToken, _backend, _google, initAuth, _initGoogle, _kToken (+10 more)

### Community 35 - "sharing.dart"
Cohesion: 0.04
Nodes (44): area, _areaSeq, _backend, best, bestD, _cache, canShare, community (+36 more)

### Community 36 - "fake_wifi.dart"
Cohesion: 0.29
Nodes (4): fake, g, hubs, r

### Community 37 - "PasswordTester.kt"
Cohesion: 0.07
Nodes (18): Attempt, MATCHED, UNSUPPORTED, WRONG_CONFIRMED, WRONG_INCONCLUSIVE, PasswordTester, Probe, MATCHED (+10 more)

### Community 38 - "backend.dart"
Cohesion: 0.03
Nodes (53): addSamplePassword, _auth, authGoogle, BackendApi, BackendAuthResult, _client, commonPasswords, confirm (+45 more)

### Community 39 - "package:flutter/material.dart"
Cohesion: 0.17
Nodes (7): MapView, here, main, mode, theme, view, wifis

### Community 40 - "community_sheet.dart"
Cohesion: 0.07
Nodes (26): SharedNetwork, build, CommunityCard, _CommunityCardState, _confirm, _connect, _copy, createState (+18 more)

### Community 41 - "share_page.dart"
Cohesion: 0.11
Nodes (16): build, _busy, createState, initState, _load, _match, _page, _password (+8 more)

### Community 42 - "State"
Cohesion: 0.14
Nodes (18): SignInPrompt, _SignInPromptState, CommunityActions, _CommunityActionsState, HistoryPage, _HistoryPageState, PasswordDialog, _PasswordDialogState (+10 more)

### Community 43 - "l10n.dart"
Cohesion: 0.20
Nodes (7): c, containsKey, language, languages, s, tr, translations

### Community 44 - "password_book.dart"
Cohesion: 0.10
Nodes (18): addSamplePassword, _backend, builtinCommonPasswords, commonPasswords, isKnownSample, _kCommonKey, _kKey, local (+10 more)

### Community 45 - "PasswordTester.kt"
Cohesion: 0.09
Nodes (3): MonitorService, BroadcastReceiver, WifiJoiner

### Community 48 - "wifi_qr.dart"
Cohesion: 0.11
Nodes (12): build, code, data, esc, image, paint, password, _QrPainter (+4 more)

### Community 50 - "places.dart"
Cohesion: 0.13
Nodes (9): _cache, client, detailed, find, gap, _key, _nextSlot, of (+1 more)

### Community 57 - "MaterialPageRoute"
Cohesion: 0.50
Nodes (3): build, build, build

## Knowledge Gaps
- **603 isolated node(s):** `MATCHED`, `WRONG`, `UNSUPPORTED`, `SKIPPED`, `ERROR` (+598 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 752 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **14 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `WifiBridge` connect `WifiBridge` to `SmartWifi.kt`?**
  _High betweenness centrality (0.028) - this node is a cross-community bridge._
- **What connects `MATCHED`, `WRONG`, `UNSUPPORTED` to the rest of the system?**
  _603 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `WifiBridge` be split into smaller, more focused modules?**
  _Cohesion score 0.05727644652250146 - nodes in this community are weakly interconnected._
- **Why does `Position` connect `routes.dart` to `wifi.dart`, `history_page.dart`, `main.dart`, `community_sheet.dart`, `map_page.dart`, `wifi_map.dart`?**
  _High betweenness centrality (0.019) - this node is a cross-community bridge._
- **Should `WifiStore.kt` be split into smaller, more focused modules?**
  _Cohesion score 0.07575757575757576 - nodes in this community are weakly interconnected._
- **Why does `SharedNetwork` connect `community_sheet.dart` to `wifi.dart`, `sharing.dart`, `backend.dart`?**
  _High betweenness centrality (0.018) - this node is a cross-community bridge._
- **Should `wifi.dart` be split into smaller, more focused modules?**
  _Cohesion score 0.02197802197802198 - nodes in this community are weakly interconnected._