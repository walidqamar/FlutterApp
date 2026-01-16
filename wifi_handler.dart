import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:wifi_scan/wifi_scan.dart';

class WifiHandler {
  static final NetworkInfo _networkInfo = NetworkInfo();

  static Future<int?> scanForSsid(String targetSSID) async {
    final canScan = await WiFiScan.instance.canStartScan();
    if (canScan != CanStartScan.yes) return null;

    await WiFiScan.instance.startScan();
    final results = await WiFiScan.instance.getScannedResults();
    
    for (var network in results) {
      if (network.ssid.replaceAll('"', '').trim() == targetSSID.trim()) {
        return network.level; 
      }
    }
    return null;
  }

  // Changed to check if ANY WiFi is connected, not just targetSSID
  static Future<bool> isAnyWifiConnected() async {
    final connectivity = await Connectivity().checkConnectivity();
    return connectivity.contains(ConnectivityResult.wifi);
  }

  static Future<bool> verifyCurrentConnection(String targetSSID) async {
    final connectivity = await Connectivity().checkConnectivity();
    if (connectivity.contains(ConnectivityResult.wifi)) {
      String? currentSsid = await _networkInfo.getWifiName();
      if (currentSsid == null) return false;
      return currentSsid.replaceAll('"', '').trim() == targetSSID.trim();
    }
    return false;
  }
}