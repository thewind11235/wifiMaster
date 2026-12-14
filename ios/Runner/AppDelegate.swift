import CoreLocation
import Flutter
import NetworkExtension
import Security
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var bridge: WifiBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "WifiBridge")?.messenger() {
      bridge = WifiBridge(messenger)
    }
  }
}

struct Wifi: Codable {
  var ssid: String
  var security = ""
  var password: String?
  var connected: Double?
  var lat: Double?
  var lng: Double?
  var accuracy: Double?
  var located: Double?
  var address: String?
}

/// Toàn bộ lịch sử nằm trong Keychain vì có chứa mật khẩu.
final class WifiStore {
  private let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "wifiMaster", kSecAttrAccount as String: "history",
  ]
  private(set) var items: [String: Wifi] = [:]

  init() {
    var q = query
    q[kSecReturnData as String] = true
    var out: CFTypeRef?
    if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data {
      items = (try? JSONDecoder().decode([String: Wifi].self, from: d)) ?? [:]
    }
  }

  func edit(_ ssid: String, _ change: (inout Wifi) -> Void) {
    var w = items[ssid] ?? Wifi(ssid: ssid)
    change(&w)
    items[ssid] = w
    save()
  }

  func delete(_ ssid: String) { items[ssid] = nil; save() }

  private func save() {
    guard let d = try? JSONEncoder().encode(items) else { return }
    if SecItemUpdate(query as CFDictionary, [kSecValueData as String: d] as CFDictionary) == errSecItemNotFound {
      var q = query
      q[kSecValueData as String] = d
      q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      SecItemAdd(q as CFDictionary, nil)
    }
  }
}

/// iOS không cho app quét Wi-Fi xung quanh hay đọc mật khẩu hệ thống:
/// chỉ biết mạng đang kết nối, và kết nối được khi người dùng nhập tên + mật khẩu.
final class WifiBridge: NSObject, FlutterStreamHandler, CLLocationManagerDelegate {
  private let store = WifiStore()
  private let lm = CLLocationManager()
  private var sink: FlutterEventSink?
  private var current: String?
  private var permissionResult: FlutterResult?
  private var positionWaiting: [FlutterResult] = []
  private var waiting: [(ssid: String, done: FlutterResult?)] = []

  init(_ messenger: FlutterBinaryMessenger) {
    super.init()
    lm.delegate = self
    lm.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    FlutterMethodChannel(name: "wifimaster", binaryMessenger: messenger).setMethodCallHandler { [weak self] c, r in
      self?.handle(c, r)
    }
    FlutterEventChannel(name: "wifimaster/events", binaryMessenger: messenger).setStreamHandler(self)
    NotificationCenter.default.addObserver(
      self, selector: #selector(active), name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  func onListen(withArguments a: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? { sink = eventSink; return nil }
  func onCancel(withArguments a: Any?) -> FlutterError? { sink = nil; return nil }

  private static var locale: Locale {
    let code = UserDefaults.standard.string(forKey: "language") ?? "system"
    return code == "system" ? .current : Locale(identifier: code)
  }

  private var allowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(lm.authorizationStatus) }

  @objc private func active() { refresh() }

  /// Phát hiện mạng đang kết nối; mạng mới thì lưu ngay rồi lấy vị trí.
  private func refresh(_ done: (() -> Void)? = nil) {
    guard allowed else { done?(); return }
    NEHotspotNetwork.fetchCurrent { net in
      DispatchQueue.main.async {
        let ssid = net?.ssid
        if let s = ssid, s != self.current {
          self.current = s
          var security: String?
          if #available(iOS 15.0, *) {
            switch net!.securityType {
            case .open: security = "OPEN"
            case .WEP: security = "WEP"
            case .personal: security = "WPA2"
            case .enterprise: security = "EAP"
            default: break
            }
          }
          self.store.edit(s) {
            $0.connected = Date().timeIntervalSince1970 * 1000
            if let x = security { $0.security = x }
          }
          self.locate(s, nil)
        }
        self.current = ssid
        self.sink?(nil)
        done?()
      }
    }
  }

  private func handle(_ c: FlutterMethodCall, _ r: @escaping FlutterResult) {
    let a = c.arguments as? [String: Any] ?? [:]
    let ssid = a["ssid"] as? String ?? ""
    switch c.method {
    case "status":
      // Không gọi refresh() ở đây: refresh báo thay đổi -> giao diện hỏi lại status -> lặp vô hạn.
      r([
        "platform": "ios", "ssid": current as Any? ?? NSNull(), "permission": allowed,
        "wifiOn": true, "locationOn": true, "monitor": false,
      ])
    case "language": r(UserDefaults.standard.string(forKey: "language") ?? "system")
    case "deviceId": r(UIDevice.current.identifierForVendor?.uuidString)
    case "get": r((a["key"] as? String).flatMap { UserDefaults.standard.string(forKey: $0) })
    case "set":
      if let k = a["key"] as? String { UserDefaults.standard.set(a["value"], forKey: k) }
      r(nil)
    case "requestPermission":
      if lm.authorizationStatus == .notDetermined, permissionResult == nil {
        permissionResult = r
        lm.requestWhenInUseAuthorization()
      } else {
        r(allowed)
      }
    case "list":
      r(store.items.values.sorted { ($0.connected ?? 0, $1.ssid) > ($1.connected ?? 0, $0.ssid) }.map { w -> [String: Any] in
        var m: [String: Any] = ["ssid": w.ssid, "security": w.security, "hasPassword": w.password != nil]
        m["connected"] = w.connected.map { Int64($0) }
        m["lat"] = w.lat
        m["lng"] = w.lng
        m["accuracy"] = w.accuracy
        m["located"] = w.located.map { Int64($0) }
        m["address"] = w.address
        return m
      })
    case "password": r(store.items[ssid]?.password)
    case "passwordCounts":
      var counts: [String: Int] = [:]
      for w in store.items.values {
        if let p = w.password, !p.isEmpty { counts[p, default: 0] += 1 }
      }
      r(counts)
    case "setPassword":
      let p = a["password"] as? String ?? ""
      store.edit(ssid) { $0.password = p.isEmpty ? nil : p }
      sink?(nil)
      r(nil)
    case "saveNetwork":
      let sec = a["security"] as? String ?? "WPA2"
      let p = a["password"] as? String ?? ""
      store.edit(ssid) {
        $0.security = sec
        $0.password = p.isEmpty ? nil : p
      }
      sink?(nil)
      r(nil)
    case "delete":
      store.delete(ssid)
      sink?(nil)
      r(nil)
    case "forget":
      // iOS chỉ cho quên mạng do chính app thêm vào.
      NEHotspotConfigurationManager.shared.getConfiguredSSIDs { ssids in
        DispatchQueue.main.async {
          guard ssids.contains(ssid) else { r("settings"); return }
          NEHotspotConfigurationManager.shared.removeConfiguration(forSSID: ssid)
          r("ok")
        }
      }
    case "locate": locate(ssid, r)
    case "position":
      guard allowed else { r(nil); return }
      if let l = lm.location, -l.timestamp.timeIntervalSinceNow < 15 {
        r(["lat": l.coordinate.latitude, "lng": l.coordinate.longitude])
      } else {
        positionWaiting.append(r)
        lm.requestLocation()
      }
    case "address":
      let lat = a["lat"] as? Double ?? 0, lng = a["lng"] as? Double ?? 0
      CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lng), preferredLocale: Self.locale) { p, _ in
        let text = p?.first.map(Self.addressText)
        // Chỉ lưu nếu mạng còn trong lịch sử và chưa đổi vị trí.
        if let text, let w = self.store.items[ssid], w.lat == lat, w.lng == lng {
          self.store.edit(ssid) { $0.address = text }
          self.sink?(nil)
        }
        r(text)
      }
    case "scan": r([])
    case "connect": connect(ssid, a["security"] as? String ?? "", a["password"] as? String ?? "", r)
    case "openMap":
      var u = URLComponents(string: "https://maps.apple.com/")!
      u.queryItems = [
        URLQueryItem(name: "ll", value: "\(a["lat"] as? Double ?? 0),\(a["lng"] as? Double ?? 0)"),
        URLQueryItem(name: "q", value: "Wi-Fi"),
      ]
      UIApplication.shared.open(u.url!)
      r(nil)
    case "openWifiSettings", "openLocationSettings", "openAppSettings":
      UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
      r(nil)
    default: r(FlutterMethodNotImplemented)
    }
  }

  private func connect(_ ssid: String, _ security: String, _ password: String, _ r: @escaping FlutterResult) {
    let conf =
      password.isEmpty
      ? NEHotspotConfiguration(ssid: ssid)
      : NEHotspotConfiguration(ssid: ssid, passphrase: password, isWEP: security == "WEP")
    conf.joinOnce = false
    NEHotspotConfigurationManager.shared.apply(conf) { err in
      DispatchQueue.main.async {
        if let e = err as NSError? {
          switch NEHotspotConfigurationError(rawValue: e.code) {
          case .userDenied where e.domain == NEHotspotConfigurationErrorDomain: r("cancelled")
          case .alreadyAssociated where e.domain == NEHotspotConfigurationErrorDomain: r("exists")
          default: r(FlutterError(code: "error", message: e.localizedDescription, details: nil))
          }
          return
        }
        // iOS không báo sai mật khẩu ở đây, nên phải xác nhận đã vào đúng mạng rồi mới lưu.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
          self.refresh {
            guard self.current == ssid else { r("failed"); return }
            if !password.isEmpty { self.store.edit(ssid) { $0.password = password } }
            self.sink?(nil)
            r("ok")
          }
        }
      }
    }
  }

  // MARK: vị trí

  private static func addressText(_ p: CLPlacemark) -> String {
    [p.name, p.subLocality, p.locality, p.administrativeArea].compactMap { $0 }.joined(separator: ", ")
  }

  private func locate(_ ssid: String, _ done: FlutterResult?) {
    guard allowed else { done?(false); return }
    waiting.append((ssid, done))
    lm.requestLocation()
  }

  func locationManager(_ m: CLLocationManager, didUpdateLocations ls: [CLLocation]) {
    guard let l = ls.last else { return }
    positionWaiting.forEach { $0(["lat": l.coordinate.latitude, "lng": l.coordinate.longitude]) }
    positionWaiting = []
    let batch = waiting
    waiting = []
    if batch.isEmpty { return }
    for w in batch {
      store.edit(w.ssid) {
        $0.lat = l.coordinate.latitude
        $0.lng = l.coordinate.longitude
        $0.accuracy = l.horizontalAccuracy
        $0.located = Date().timeIntervalSince1970 * 1000
        $0.address = nil
      }
      w.done?(true)
    }
    sink?(nil)
    CLGeocoder().reverseGeocodeLocation(l, preferredLocale: Self.locale) { p, _ in
      guard let p = p?.first else { return }
      let text = Self.addressText(p)
      for w in batch where self.store.items[w.ssid] != nil { self.store.edit(w.ssid) { $0.address = text } }
      self.sink?(nil)
    }
  }

  func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {
    positionWaiting.forEach { $0(nil) }
    positionWaiting = []
    waiting.forEach { $0.done?(false) }
    waiting = []
  }

  func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
    guard lm.authorizationStatus != .notDetermined else { return }
    sink?(nil)
    permissionResult?(allowed)
    permissionResult = nil
    refresh()
  }
}
