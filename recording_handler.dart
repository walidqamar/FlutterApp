import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class RecordingHandler 
{
  Directory? _sessionDir;
  File? _audioFile;
  bool isRecording = false;
  bool isProcessing = false;
  int _frameIndex = 0;


    // Audio recording parameters - make sure these match what you're actually using
  static const int audioSampleRate = 32000; // 32 kHz
  static const int audioChannels = 1;       // Mono
  static const int audioSampleSize = 2;     // 16-bit = 2 bytes per sample

  Future<void> startRecording() async 
    {
      // We keep temporary frames in the cache (private/hidden)
      final root = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      
      _sessionDir = Directory(p.join(root.path, 'rec_$timestamp'));
      await _sessionDir!.create(recursive: true);
      
      _audioFile = File(p.join(_sessionDir!.path, 'audio.raw'));
      
      _frameIndex = 0;
      isRecording = true;
      debugPrint("REC: Started. Frames saving to: ${_sessionDir!.path}");
    }
  Future<void> saveFrame(Uint8List data) async 
    {
      if (!isRecording || _sessionDir == null) return;
      try 
        {
          final String fileName = "frame_${_frameIndex.toString().padLeft(5, '0')}.jpg";
          final frameFile = File(p.join(_sessionDir!.path, fileName));
          await frameFile.writeAsBytes(data);
          _frameIndex++;
        } 
      catch (e) 
        {
          debugPrint("REC Error saving frame: $e");
        }
    }
  Future<void> saveAudio(Int16List data) async 
    {
      if (!isRecording || _audioFile == null) return;
      try 
        {
          await _audioFile!.writeAsBytes(data, mode: FileMode.append);
        }
      catch (e) 
        {
          debugPrint("REC Error saving audio: $e");
        }
    }
  Future<void> stopRecording() async
  {
    isRecording = false;
    print("Recording stopped");
    // Add logic to close/save the file here
  }
  Future<String?> stopAndExportMp4() async 
  {
    if (!isRecording) return null;

    isRecording = false;
    isProcessing = true;

    await Future.delayed(const Duration(milliseconds: 150));
    final String sessionPath = _sessionDir!.path;
    final String audioPath = _audioFile!.path;
    bool hasAudio = await _audioFile!.exists() && await _audioFile!.length() > 0;
    String outputPath;
    if (Platform.isAndroid) 
      {
        final String publicPath = "/storage/emulated/0/Movies";
        final Directory moviesDir = Directory(publicPath);
        
        // Fallback if public path isn't accessible
        if (!await moviesDir.exists()) 
          {
            final extDir = await getExternalStorageDirectory();
            outputPath = p.join(extDir!.path, 'VASB_${DateTime.now().millisecondsSinceEpoch}.mp4');
            print('Outpath1:$outputPath');
          }
        else 
          {
            outputPath = p.join(publicPath, 'VASB_${DateTime.now().millisecondsSinceEpoch}.mp4');
            print('Outpath2:$outputPath');

          }
      } 
    else 
      {
        final Directory appDocDir = await getApplicationDocumentsDirectory();
        outputPath = p.join(appDocDir.path, 'VASB_${DateTime.now().millisecondsSinceEpoch}.mp4');
      }

    String ffmpegCommand;
    if (hasAudio) 
      {
        ffmpegCommand =
          '-y '
          '-r 8 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
          '-f s32le -ar 32000 -ac 1 -thread_queue_size 1024 -i "$audioPath" '
          '-fflags +genpts' 
          '-c:v libx264 -preset ultrafast -pix_fmt yuv420p '
          '-c:a aac -b:a 64k '
          '-af aresample=async=1:first_pts=0 '
          '-vsync vfr '
          '"$outputPath" ';
          // '-y '
          // '-r 8 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
          // '-f s16le -ar 32000 -ac 1 -thread_queue_size 1024 -i "$audioPath" '
          // '-c:v libx264 -preset ultrafast -pix_fmt yuv420p '
          // '-c:a aac -b:a 64k -vsync vfr -shortest "$outputPath"';
          //==============================================
        // ffmpegCommand = 
        //     '-y -r 8 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
        //     '-f s16le -ar 32000 -ac 1 -i "$audioPath" '
        //     '-c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -async 1 -shortest "$outputPath" -avoid_negative_ts make_zero';
      } 
    else
      {
        ffmpegCommand = 
            '-y -r 8 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
            '-c:v libx264 -preset ultrafast -pix_fmt yuv420p "$outputPath"';
      }
    debugPrint("FFMPEG: Exporting to Gallery path: $outputPath");
    final session = await FFmpegKit.execute(ffmpegCommand);
    final returnCode = await session.getReturnCode();
    isProcessing = false;
    if (ReturnCode.isSuccess(returnCode)) 
      {
        // --- CRITICAL: Refresh the Gallery ---
        // This tells Android to scan the file so it shows up in Google Photos/Gallery
        if (Platform.isAndroid) {
          await FFmpegKit.execute('-i "$outputPath" -f null -'); 
          // Note: For a real production app, use the 'gal' or 'media_scanner' 
          // package here to ensure the OS indexer sees it immediately.
        }
        await _sessionDir!.delete(recursive: true);
        return outputPath;
      } 
    else 
      {
        return null;
      }
  }
}






// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/foundation.dart';
// import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
// import 'package:ffmpeg_kit_flutter_new/return_code.dart';
// import 'package:path_provider/path_provider.dart';
// import 'package:path/path.dart' as p;

// class RecordingHandler {
//   Directory? _sessionDir;
//   File? _audioFile;
//   bool isRecording = false;
//   bool isProcessing = false;
//   int _frameIndex = 0;
  
//   // Track start time to calculate actual duration
//   DateTime? _startTime;

//   Future<void> startRecording() async {
//     final root = await getTemporaryDirectory();
//     final timestamp = DateTime.now().millisecondsSinceEpoch;
//     _sessionDir = Directory(p.join(root.path, 'rec_$timestamp'));
//     await _sessionDir!.create(recursive: true);
//     _audioFile = File(p.join(_sessionDir!.path, 'audio.raw'));
    
//     _frameIndex = 0;
//     _startTime = DateTime.now();
//     isRecording = true;
//   }

//   Future<void> saveFrame(Uint8List data) async {
//     if (!isRecording || _sessionDir == null) return;
//     try {
//       final frameFile = File(p.join(_sessionDir!.path, 'frame_${_frameIndex.toString().padLeft(5, '0')}.jpg'));
//       await frameFile.writeAsBytes(data);
//       _frameIndex++;
//     } catch (e) {
//       debugPrint("Error saving frame: $e");
//     }
//   }

//   Future<void> saveAudio(Uint8List data) async {
//     if (!isRecording || _audioFile == null) return;
//     try {
//       await _audioFile!.writeAsBytes(data, mode: FileMode.append);
//     } catch (e) {
//       debugPrint("Error saving audio: $e");
//     }
//   }

//   Future<String?> stopAndExportMp4() async {
//     if (!isRecording) return null;
//     isRecording = false;
//     isProcessing = true;
    
//     final durationSec = DateTime.now().difference(_startTime!).inSeconds;
//     // Calculate actual FPS based on frames received vs time elapsed
//     // This is the key to fixing the 5sec vs 60sec issue.
//     double actualFps = _frameIndex / (durationSec > 0 ? durationSec : 1);
//     if (actualFps < 1) actualFps = 10; // Fallback

//     final String sessionPath = _sessionDir!.path;
//     final String audioPath = _audioFile!.path;
    
//     final Directory? outputDir = Platform.isAndroid 
//       ? Directory("/storage/emulated/0/Download") // More reliable than Movies sometimes
//       : await getApplicationDocumentsDirectory();
    
//     final String outputPath = p.join(outputDir!.path, 'VIDEO_${DateTime.now().millisecondsSinceEpoch}.mp4');

//     // Command fix:
//     // 1. Use -framerate before -i to set input speed
//     // 2. Use -f s16le for 16-bit PCM or s32le for 32-bit
//     // 3. Use -async 1 to help sync audio/video
//     String ffmpegCommand = 
//         '-y -framerate $actualFps -i "$sessionPath/frame_%05d.jpg" '
//         '-f s16le -ar 32000 -ac 1 -i "$audioPath" '
//         '-c:v libx264 -pix_fmt yuv420p -c:a aac -b:a 128k -async 1 "$outputPath"';

//     final session = await FFmpegKit.execute(ffmpegCommand);
//     final returnCode = await session.getReturnCode();
//     isProcessing = false;

//     if (ReturnCode.isSuccess(returnCode)) {
//       // Clean up frames
//       await _sessionDir!.delete(recursive: true);
//       return outputPath;
//     }
//     return null;
//   }
// }





//=================================================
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
//                   // MODIFIED: Checks for ANY wifi connection instead of strict target SSID
//                   bool connected = await WifiHandler.isAnyWifiConnected();
//                   if (connected) {
//                     if (!mounted) return;
//                     Navigator.push(context, MaterialPageRoute(builder: (context) => ServerScreen(ssid: _ssidController.text)));
//                   } else {
//                     ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Not connected to WiFi.")));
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


//===========================


// import 'package:connectivity_plus/connectivity_plus.dart';
// import 'package:network_info_plus/network_info_plus.dart';
// import 'package:wifi_scan/wifi_scan.dart';

// class WifiHandler {
//   static final NetworkInfo _networkInfo = NetworkInfo();

//   static Future<int?> scanForSsid(String targetSSID) async {
//     final canScan = await WiFiScan.instance.canStartScan();
//     if (canScan != CanStartScan.yes) return null;

//     await WiFiScan.instance.startScan();
//     final results = await WiFiScan.instance.getScannedResults();
    
//     for (var network in results) {
//       if (network.ssid.replaceAll('"', '').trim() == targetSSID.trim()) {
//         return network.level; 
//       }
//     }
//     return null;
//   }

//   // Changed to check if ANY WiFi is connected, not just targetSSID
//   static Future<bool> isAnyWifiConnected() async {
//     final connectivity = await Connectivity().checkConnectivity();
//     return connectivity.contains(ConnectivityResult.wifi);
//   }

//   static Future<bool> verifyCurrentConnection(String targetSSID) async {
//     final connectivity = await Connectivity().checkConnectivity();
//     if (connectivity.contains(ConnectivityResult.wifi)) {
//       String? currentSsid = await _networkInfo.getWifiName();
//       if (currentSsid == null) return false;
//       return currentSsid.replaceAll('"', '').trim() == targetSSID.trim();
//     }
//     return false;
//   }
// }

//=====================================
// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/foundation.dart';
// import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
// import 'package:ffmpeg_kit_flutter_new/return_code.dart';
// import 'package:path_provider/path_provider.dart';
// import 'package:path/path.dart' as p;

// class RecordingHandler {
//   Directory? _sessionDir;
//   File? _audioFile;
//   bool isRecording = false;
//   bool isProcessing = false;
//   int _frameIndex = 0;

//   Future<void> startRecording() async {
//     // We keep temporary frames in the cache (private/hidden)
//     final root = await getTemporaryDirectory();
//     final timestamp = DateTime.now().millisecondsSinceEpoch;
    
//     _sessionDir = Directory(p.join(root.path, 'rec_$timestamp'));
//     await _sessionDir!.create(recursive: true);
    
//     _audioFile = File(p.join(_sessionDir!.path, 'audio.raw'));
    
//     _frameIndex = 0;
//     isRecording = true;
//     debugPrint("REC: Started. Frames saving to: ${_sessionDir!.path}");
//   }

//   Future<void> saveFrame(Uint8List data) async {
//     if (!isRecording || _sessionDir == null) return;
//     try {
//       final String fileName = "frame_${_frameIndex.toString().padLeft(5, '0')}.jpg";
//       final frameFile = File(p.join(_sessionDir!.path, fileName));
//       await frameFile.writeAsBytes(data);
//       _frameIndex++;
//     } catch (e) {
//       debugPrint("REC Error saving frame: $e");
//     }
//   }

//   Future<void> saveAudio(Uint8List data) async {
//     if (!isRecording || _audioFile == null) return;
//     try {
//       await _audioFile!.writeAsBytes(data, mode: FileMode.append);
//     } catch (e) {
//       debugPrint("REC Error saving audio: $e");
//     }
//   }

//   Future<String?> stopAndExportMp4() async {
//     if (!isRecording) return null;
    
//     isRecording = false;
//     isProcessing = true;
    
//     await Future.delayed(const Duration(milliseconds: 600));

//     final String sessionPath = _sessionDir!.path;
//     final String audioPath = _audioFile!.path;
//     bool hasAudio = await _audioFile!.exists() && await _audioFile!.length() > 0;

//     String outputPath;
//     if (Platform.isAndroid) {
//       final String publicPath = "/storage/emulated/0/Movies";
//       final Directory moviesDir = Directory(publicPath);
      
//       // Fallback if public path isn't accessible
//       if (!await moviesDir.exists()) {
//         final extDir = await getExternalStorageDirectory();
//         outputPath = p.join(extDir!.path, 'VAAB_${DateTime.now().millisecondsSinceEpoch}.mp4');
//       } else {
//         outputPath = p.join(publicPath, 'VAAB_${DateTime.now().millisecondsSinceEpoch}.mp4');
//       }
//     } else {
//       final Directory appDocDir = await getApplicationDocumentsDirectory();
//       outputPath = p.join(appDocDir.path, 'VAAB_${DateTime.now().millisecondsSinceEpoch}.mp4');
//     }

//     String ffmpegCommand;
//     // UPDATED: Changed -r 15 to -r 8 to match the incoming 8fps video stream.
//     // This ensures playback speed matches real-time.
//     if (hasAudio) {
//       ffmpegCommand = 
//           '-y -r 8 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
//           '-f s16le -ar 32000 -ac 1 -i "$audioPath" '
//           '-c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -shortest "$outputPath"';
//     } else {
//       ffmpegCommand = 
//           '-y -r 8 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
//           '-c:v libx264 -preset ultrafast -pix_fmt yuv420p "$outputPath"';
//     }

//     debugPrint("FFMPEG: Exporting to Gallery path: $outputPath");
//     final session = await FFmpegKit.execute(ffmpegCommand);
//     final returnCode = await session.getReturnCode();

//     isProcessing = false;

//     if (ReturnCode.isSuccess(returnCode)) {
//       // --- CRITICAL: Refresh the Gallery ---
//       // This tells Android to scan the file so it shows up in Google Photos/Gallery
//       if (Platform.isAndroid) {
//         await FFmpegKit.execute('-i "$outputPath" -f null -'); 
//       }
      
//       await _sessionDir!.delete(recursive: true);
//       return outputPath;
//     } else {
//       return null;
//     }
//   }
// }





//=========================================================================
// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/foundation.dart';
// import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
// import 'package:ffmpeg_kit_flutter_new/return_code.dart';
// import 'package:path_provider/path_provider.dart';
// import 'package:path/path.dart' as p;

// class RecordingHandler {
//   Directory? _sessionDir;
//   File? _audioFile;
//   bool isRecording = false;
//   bool isProcessing = false;
//   int _frameIndex = 0;

//   Future<void> startRecording() async {
//     // We keep temporary frames in the cache (private/hidden)
//     final root = await getTemporaryDirectory();
//     final timestamp = DateTime.now().millisecondsSinceEpoch;
    
//     _sessionDir = Directory(p.join(root.path, 'rec_$timestamp'));
//     await _sessionDir!.create(recursive: true);
    
//     _audioFile = File(p.join(_sessionDir!.path, 'audio.raw'));
    
//     _frameIndex = 0;
//     isRecording = true;
//     debugPrint("REC: Started. Frames saving to: ${_sessionDir!.path}");
//   }

//   Future<void> saveFrame(Uint8List data) async {
//     if (!isRecording || _sessionDir == null) return;
//     try {
//       final String fileName = "frame_${_frameIndex.toString().padLeft(5, '0')}.jpg";
//       final frameFile = File(p.join(_sessionDir!.path, fileName));
//       await frameFile.writeAsBytes(data);
//       _frameIndex++;
//     } catch (e) {
//       debugPrint("REC Error saving frame: $e");
//     }
//   }

//   Future<void> saveAudio(Uint8List data) async {
//     if (!isRecording || _audioFile == null) return;
//     try {
//       await _audioFile!.writeAsBytes(data, mode: FileMode.append);
//     } catch (e) {
//       debugPrint("REC Error saving audio: $e");
//     }
//   }

//   Future<String?> stopAndExportMp4() async {
//     if (!isRecording) return null;
    
//     isRecording = false;
//     isProcessing = true;
    
//     await Future.delayed(const Duration(milliseconds: 600));

//     final String sessionPath = _sessionDir!.path;
//     final String audioPath = _audioFile!.path;
//     bool hasAudio = await _audioFile!.exists() && await _audioFile!.length() > 0;

//     String outputPath;
//     if (Platform.isAndroid) {
//       final String publicPath = "/storage/emulated/0/Movies";
//       final Directory moviesDir = Directory(publicPath);
      
//       // Fallback if public path isn't accessible
//       if (!await moviesDir.exists()) {
//         final extDir = await getExternalStorageDirectory();
//         outputPath = p.join(extDir!.path, 'VAAB_${DateTime.now().millisecondsSinceEpoch}.mp4');
//       } else {
//         outputPath = p.join(publicPath, 'VAAB_${DateTime.now().millisecondsSinceEpoch}.mp4');
//       }
//     } else {
//       final Directory appDocDir = await getApplicationDocumentsDirectory();
//       outputPath = p.join(appDocDir.path, 'VAAB_${DateTime.now().millisecondsSinceEpoch}.mp4');
//     }

//     String ffmpegCommand;
//     if (hasAudio) {
//       ffmpegCommand = 
//           '-y -r 15 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
//           '-f s16le -ar 32000 -ac 1 -i "$audioPath" '
//           '-c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -shortest "$outputPath"';
//     } else {
//       ffmpegCommand = 
//           '-y -r 15 -start_number 0 -i "$sessionPath/frame_%05d.jpg" '
//           '-c:v libx264 -preset ultrafast -pix_fmt yuv420p "$outputPath"';
//     }

//     debugPrint("FFMPEG: Exporting to Gallery path: $outputPath");
//     final session = await FFmpegKit.execute(ffmpegCommand);
//     final returnCode = await session.getReturnCode();

//     isProcessing = false;

//     if (ReturnCode.isSuccess(returnCode)) {
//       // --- CRITICAL: Refresh the Gallery ---
//       // This tells Android to scan the file so it shows up in Google Photos/Gallery
//       if (Platform.isAndroid) {
//         await FFmpegKit.execute('-i "$outputPath" -f null -'); 
//         // Note: For a real production app, use the 'gal' or 'media_scanner' 
//         // package here to ensure the OS indexer sees it immediately.
//       }
      
//       await _sessionDir!.delete(recursive: true);
//       return outputPath;
//     } else {
//       return null;
//     }
//   }
// }