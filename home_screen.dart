import 'package:flutter/material.dart';
import 'package:app_settings/app_settings.dart';
import 'wifi_handler.dart';
import 'server_screen.dart';

class HomeScreen extends StatefulWidget
  {
    const HomeScreen({super.key});
    
    @override
    State<HomeScreen> createState() => _HomeScreenState();
  }

class _HomeScreenState extends State<HomeScreen>
  {
    final TextEditingController _ssidController = TextEditingController(text: "CamTest0");
    String _status = "Standby";
    int? _rssi;
    bool _isScanning = false;
    // Helper to determine color based on RSSI
    Color _getSignalColor(int? rssi)
      {
        if (rssi == null) return Colors.grey;
        if (rssi >= -60) return Colors.greenAccent;
        if (rssi >= -75) return Colors.orangeAccent;
        return Colors.redAccent;
      }
    String _getSignalLabel(int? rssi) 
      {
        if (rssi == null) return "Unknown";
        if (rssi >= -60) return "Excellent";
        if (rssi >= -75) return "Fair";
        return "Weak";
      }
    Future<void> _runFlow() async 
      {
        setState(() 
          {
            _isScanning = true;
            _status = "Scanning airwaves...";
          });
        int? foundRssi = await WifiHandler.scanForSsid(_ssidController.text);
        setState(() 
          {
            _isScanning = false;
            _rssi = foundRssi;
          });
        if (foundRssi != null) 
          {
            setState(() => _status = "Found! Opening WiFi Settings...");
            // Wait a moment so user sees the "Found" state
            await Future.delayed(const Duration(seconds: 1));
            AppSettings.openAppSettings(type: AppSettingsType.wifi);
          } 
        else
          {
            setState(() => _status = "Device not found in range.");
          }
      }
    @override
    Widget build(BuildContext context)
     {
      return Scaffold(
        backgroundColor: const Color(0xFF0F172A), // Modern Dark Navy
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("VASB", style: TextStyle(color: Color.fromARGB(255, 238, 223, 2), fontSize: 32, fontWeight: FontWeight.bold)),
                const Text("Stream Controller", style: TextStyle(color: Color.fromARGB(255, 83, 122, 141), fontSize: 16)),
                const SizedBox(height: 40),
                
                // Input Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                  ),
                  child: Column(
                    children: [
                      TextField(
                        controller: _ssidController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: "Target SSID",
                          labelStyle: const TextStyle(color: Colors.blueAccent),
                          enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white.withOpacity(0.3))),
                        ),
                      ),
                      const SizedBox(height: 25),
                      
                      // RSSI INDICATOR
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_status, style: const TextStyle(color: Colors.white70, fontSize: 14)),
                              if (_rssi != null) 
                                Text("${_getSignalLabel(_rssi)} ($_rssi dBm)", 
                                  style: TextStyle(color: _getSignalColor(_rssi), fontWeight: FontWeight.bold, fontSize: 18)),
                            ],
                          ),
                          Icon(Icons.wifi, size: 40, color: _getSignalColor(_rssi)),
                        ],
                      ),
                    ],
                  ),
                ),
                
                const Spacer(),

                // Primary Actions
                ElevatedButton(
                  onPressed: _isScanning ? null : _runFlow,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 60),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                    elevation: 0,
                  ),
                  child: _isScanning 
                    ? const CircularProgressIndicator(color: Colors.white) 
                    : const Text("SCAN & CONNECT", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 15),
                
                OutlinedButton(
                  onPressed: () async {
                    // MODIFIED: Checks for ANY wifi connection instead of strict target SSID
                    bool connected = await WifiHandler.isAnyWifiConnected();
                    if (connected) {
                      if (!mounted) return;
                      Navigator.push(context, MaterialPageRoute(builder: (context) => ServerScreen(ssid: _ssidController.text)));
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Not connected to WiFi.")));
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white24),
                    minimumSize: const Size(double.infinity, 60),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                  child: const Text("LAUNCH SERVER", style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

//====================================================================================
// import 'package:flutter/material.dart';
// import 'package:app_settings/app_settings.dart';
// import 'wifi_handler.dart';
// import 'server_screen.dart';

// class HomeScreen extends StatefulWidget {
//   const HomeScreen({super.key});

//   @override
//   State<HomeScreen> createState() => _HomeScreenState();
// }

// class _HomeScreenState extends State<HomeScreen> {
//   final TextEditingController _ssidController = TextEditingController(text: "EagleWest34");
//   String _status = "Standby";
//   int? _rssi;
//   bool _isScanning = false;

//   // Helper to determine color based on RSSI
//   Color _getSignalColor(int? rssi) {
//     if (rssi == null) return Colors.grey;
//     if (rssi >= -60) return Colors.greenAccent;
//     if (rssi >= -75) return Colors.orangeAccent;
//     return Colors.redAccent;
//   }

//   String _getSignalLabel(int? rssi) {
//     if (rssi == null) return "Unknown";
//     if (rssi >= -60) return "Excellent";
//     if (rssi >= -75) return "Fair";
//     return "Weak";
//   }

//   Future<void> _runFlow() async {
//     setState(() {
//       _isScanning = true;
//       _status = "Scanning airwaves...";
//     });

//     int? foundRssi = await WifiHandler.scanForSsid(_ssidController.text);

//     setState(() {
//       _isScanning = false;
//       _rssi = foundRssi;
//     });

//     if (foundRssi != null) {
//       setState(() => _status = "Found! Opening WiFi Settings...");
//       // Wait a moment so user sees the "Found" state
//       await Future.delayed(const Duration(seconds: 1));
//       AppSettings.openAppSettings(type: AppSettingsType.wifi);
//     } else {
//       setState(() => _status = "Device not found in range.");
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: const Color(0xFF0F172A), // Modern Dark Navy
//       body: SafeArea(
//         child: Padding(
//           padding: const EdgeInsets.all(24.0),
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               const Text("VAAB", style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
//               const Text("Stream Controller", style: TextStyle(color: Colors.blueGrey, fontSize: 16)),
//               const SizedBox(height: 40),
              
//               // Input Card
//               Container(
//                 padding: const EdgeInsets.all(20),
//                 decoration: BoxDecoration(
//                   color: Colors.white.withOpacity(0.05),
//                   borderRadius: BorderRadius.circular(20),
//                   border: Border.all(color: Colors.white.withOpacity(0.1)),
//                 ),
//                 child: Column(
//                   children: [
//                     TextField(
//                       controller: _ssidController,
//                       style: const TextStyle(color: Colors.white),
//                       decoration: InputDecoration(
//                         labelText: "Target SSID",
//                         labelStyle: const TextStyle(color: Colors.blueAccent),
//                         enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white.withOpacity(0.3))),
//                       ),
//                     ),
//                     const SizedBox(height: 25),
                    
//                     // RSSI INDICATOR
//                     Row(
//                       mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                       children: [
//                         Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             Text(_status, style: const TextStyle(color: Colors.white70, fontSize: 14)),
//                             if (_rssi != null) 
//                               Text("${_getSignalLabel(_rssi)} ($_rssi dBm)", 
//                                 style: TextStyle(color: _getSignalColor(_rssi), fontWeight: FontWeight.bold, fontSize: 18)),
//                           ],
//                         ),
//                         Icon(Icons.wifi, size: 40, color: _getSignalColor(_rssi)),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),
              
//               const Spacer(),

//               // Primary Actions
//               ElevatedButton(
//                 onPressed: _isScanning ? null : _runFlow,
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: Colors.blueAccent,
//                   foregroundColor: Colors.white,
//                   minimumSize: const Size(double.infinity, 60),
//                   shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
//                   elevation: 0,
//                 ),
//                 child: _isScanning 
//                   ? const CircularProgressIndicator(color: Colors.white) 
//                   : const Text("SCAN & CONNECT", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
//               ),
//               const SizedBox(height: 15),
              
//               OutlinedButton(
//                 onPressed: () async {
//                   bool connected = await WifiHandler.verifyCurrentConnection(_ssidController.text);
//                   if (connected) {
//                     if (!mounted) return;
//                     Navigator.push(context, MaterialPageRoute(builder: (context) => ServerScreen(ssid: _ssidController.text)));
//                   } else {
//                     ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Not connected to the target WiFi yet.")));
//                   }
//                 },
//                 style: OutlinedButton.styleFrom(
//                   side: const BorderSide(color: Colors.white24),
//                   minimumSize: const Size(double.infinity, 60),
//                   shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
//                 ),
//                 child: const Text("LAUNCH SERVER", style: TextStyle(color: Colors.white)),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }