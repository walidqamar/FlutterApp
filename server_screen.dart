
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'wifi_handler.dart';
import 'recording_handler.dart';

class ServerScreen extends StatefulWidget 
  {
    final String ssid;
    const ServerScreen({super.key, required this.ssid});

    @override
    State<ServerScreen> createState() => _ServerScreenState();
  }

class _ServerScreenState extends State<ServerScreen>
    {
      HttpServer? _vServer;
      HttpServer? _aServer;
      Uint8List? _frame;
      int _count = 0;
      int _rssi = 0;
      Timer? _rssiTimer;
      final List<WebSocket> _activeSockets = [];
      final RecordingHandler _recorder = RecordingHandler();

      // Recording Timer variables
      Stopwatch _stopwatch = Stopwatch();
      Timer? _recordTimer;
      String _recordDuration = "00:00";

      @override
      void initState() {
        super.initState();
        _startServers();
        _initAudio();
        _startRssiPolling();
      }


        Future<void> _initAudio() async {
        try {
          await FlutterPcmSound.setup(sampleRate: 32000, channelCount: 1);
          await FlutterPcmSound.setLogLevel(LogLevel.none);
          debugPrint("Audio Setup Complete: 32000Hz Mono");
        } catch (e) {
          debugPrint("Audio Init Error: $e");
        }
      }

      void _startServers() async {
        try {

          // Video Server (Port 8888)
          _vServer = await HttpServer.bind(InternetAddress.anyIPv4, 8888, shared: true);
          _vServer!.listen((req) async {
            if (WebSocketTransformer.isUpgradeRequest(req)) {
              var socket = await WebSocketTransformer.upgrade(req);
              _activeSockets.add(socket);
              socket.listen((data) {
                final Uint8List frameData = data is Uint8List ? data : Uint8List.fromList(data);
                if (_recorder.isRecording) _recorder.saveFrame(frameData);
                if (mounted) {
                  setState(() {
                    _frame = frameData;
                    _count++;
                  });
                }
              }, onDone: () => _activeSockets.remove(socket));
            }
          });
          



          _aServer = await HttpServer.bind(InternetAddress.anyIPv4, 8889, shared: true);
          print('--- Audio Server listening on port 8889 ---');

          _aServer!.listen((req) async {
            if (WebSocketTransformer.isUpgradeRequest(req)) {
              var socket = await WebSocketTransformer.upgrade(req);
              _activeSockets.add(socket);
              
              // Start playing once a client connects
              await FlutterPcmSound.play();

              socket.listen(
                (data) {
                  final Uint8List rawBytes = data is Uint8List ? data : Uint8List.fromList(data);
                  
                  final Int16List pcm16Samples = rawBytes.buffer.asInt16List(
                    rawBytes.offsetInBytes, 
                    rawBytes.length ~/ 2
                  );

                  try {
                    FlutterPcmSound.feed(PcmArrayInt16.fromList(pcm16Samples));
                    
                    if (_recorder.isRecording) {
                      _recorder.saveAudio(pcm16Samples);
                    }
                  } catch (e) {
                    debugPrint("Audio Feed Error: $e");
                  }
                },
                onDone: () {
                  _activeSockets.remove(socket);
                  FlutterPcmSound.stop();
                  print('DEBUG: Audio Client Disconnected');
                },
                onError: (error) => print('DEBUG: WebSocket Error: $error'),
              );
            }
          });

          
        } catch (e) {
          debugPrint("Server Error: $e");
        }
      }


                                    
  /// Explicitly shuts down all streams and servers before popping
  void _terminateAndExit() async 
  {
    // 1. Stop Recording if active
    if (_recorder.isRecording) {
      _recordTimer?.cancel();
      _stopwatch.stop();
      _recorder.isRecording = false;
     
    }
   FlutterPcmSound.stop();
      FlutterPcmSound.release();
    // 2. Stop Timers
    _rssiTimer?.cancel();

    // 3. Close WebSockets
    // MODIFIED: Iterate over a copy to avoid concurrent modification during loop if onDone triggers
    for (var socket in List.from(_activeSockets)) {
      await socket.close();
    }
    _activeSockets.clear();

    // 4. Shut down Servers
    await _vServer?.close(force: true);
    await _aServer?.close(force: true);

    // 5. Release Audio
    await FlutterPcmSound.release();

    if (mounted) {
      Navigator.pop(context);
    }
  }

  void _toggleRecording() async {
    if (_recorder.isRecording) {
      _recordTimer?.cancel();
      _stopwatch.stop();
      setState(() => _recorder.isProcessing = true);
      
      String? resultPath = await _recorder.stopAndExportMp4();
      
      if (mounted) {
        setState(() {
          _recorder.isProcessing = false;
          _recordDuration = "00:00";
          _stopwatch.reset();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(resultPath != null ? "Saved to Gallery" : "Export Failed"),
            backgroundColor: resultPath != null ? Colors.green : Colors.red,
            behavior: SnackBarBehavior.floating,
          )
        );
      }
    } else {
      await _recorder.startRecording();
      _stopwatch.start();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (mounted) {
          setState(() {
            _recordDuration = _stopwatch.elapsed.inMinutes.toString().padLeft(2, '0') + ":" + 
                             (_stopwatch.elapsed.inSeconds % 60).toString().padLeft(2, '0');
          });
        }
      });
      setState(() {});
    }
  }

  void _startRssiPolling() 
  {
    _rssiTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
      int? currentRssi = await WifiHandler.scanForSsid(widget.ssid);
      if (mounted && currentRssi != null) setState(() => _rssi = currentRssi);
    });
  }

  @override
  void dispose() 
  {
    _rssiTimer?.cancel();
    _recordTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: _frame != null
                ? Image.memory(_frame!, gaplessPlayback: true, fit: BoxFit.contain)
                : const Center(child: CircularProgressIndicator(color: Colors.white24)),
          ),

          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 20,
            right: 20,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      Icon(Icons.sensors, size: 16, color: _rssi > -67 ? Colors.greenAccent : Colors.orange),
                      const SizedBox(width: 6),
                      Text("$_rssi dBm", style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ),

                // TERMINATE SERVER BUTTON
                GestureDetector(
                  onTap: _terminateAndExit,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [const BoxShadow(color: Colors.black26, blurRadius: 4)],
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.power_settings_new, color: Colors.white, size: 18),
                        SizedBox(width: 8),
                        Text(
                          "TERMINATE SERVER",
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_recorder.isRecording)
            Positioned(
              top: MediaQuery.of(context).padding.top + 60,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: Colors.red.withOpacity(0.9), borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.circle, color: Colors.white, size: 10),
                      const SizedBox(width: 6),
                      Text(_recordDuration, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ),

          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Column(
              children: [
                if (_recorder.isProcessing)
                  const Column(
                    children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 15),
                      Text("PROCESSING...", style: TextStyle(color: Colors.white, letterSpacing: 1.5, fontSize: 12)),
                    ],
                  )
                else
                  GestureDetector(
                    onTap: _toggleRecording,
                    child: Container(
                      height: 80,
                      width: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                      ),
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          height: _recorder.isRecording ? 28 : 60,
                          width: _recorder.isRecording ? 28 : 60,
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(_recorder.isRecording ? 4 : 30),
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  "LIVE FEED • FRAMES: $_count",
                  style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}



// import 'dart:async';
// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/material.dart';
// import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
// // Changed from flutter_pcm_sound
// // Changed from flutter_pcm_sound
// import 'wifi_handler.dart';
// import 'recording_handler.dart';

// class ServerScreen extends StatefulWidget 
//   {
//     final String ssid;
//     const ServerScreen({super.key, required this.ssid});

//     @override
//     State<ServerScreen> createState() => _ServerScreenState();
//   }

// class _ServerScreenState extends State<ServerScreen>
//     {
//       HttpServer? _vServer;
//       HttpServer? _aServer;
//       Uint8List? _frame;
//       int _count = 0;
//       int _rssi = 0;
//       Timer? _rssiTimer;
//       final List<WebSocket> _activeSockets = [];
//       final RecordingHandler _recorder = RecordingHandler();

//       // Recording Timer variables
//       Stopwatch _stopwatch = Stopwatch();
//       Timer? _recordTimer;
//       String _recordDuration = "00:00";

//       @override
//       void initState() {
//         super.initState();
//         _startServers();
//         _initAudio();
//         _startRssiPolling();
//       }


//         Future<void> _initAudio() async {
//         try {
//           // 32000Hz, Mono. 
//           await FlutterPcmSound.setup(sampleRate: 32000, channelCount: 1);
//           await FlutterPcmSound.setLogLevel(LogLevel.none);
//           await FlutterPcmSound.play(); 
//           debugPrint("Audio Setup Complete");
//           _startServers();
//         } catch (e) {
//           debugPrint("Audio Init Error: $e");
//         }
//       }
//       Int16List bytesToInt16(Uint8List bytes)
//         {
//           final byteData = ByteData.sublistView(bytes);
//           final samples = Int16List(bytes.lengthInBytes ~/ 2);
//           print("byteData: $byteData");
//           print("samples before loop: $samples");
//           for (int i = 0; i < samples.length; i++) 
//           {
//               samples[i] = byteData.getInt16(i * 2, Endian.little);
//               // print('sample[$i] = ${samples[i]}');
//           }
//           print("return samples: $samples");
//           return samples;  
//         }
// final List<int> _audioBuffer = [];
// void _pushAudio(Int16List pcm) 
//   {
//     _audioBuffer.addAll(pcm);
//     const int chunkSize = 1024; // ~32ms @ 32kHz
//     while (_audioBuffer.length >= chunkSize)
//       {
//         final chunk = Int16List.fromList(_audioBuffer.sublist(0, chunkSize), );
//         _audioBuffer.removeRange(0, chunkSize);
//         FlutterPcmSound.feed(PcmArrayInt16.fromList(chunk),);
//       }
//   }
//       void _startServers() async 
//       {
//         try 
//         { 
//           // Video Server (Port 8888)
//           _vServer = await HttpServer.bind(InternetAddress.anyIPv4, 8888, shared: true);
//           _vServer!.listen((req) async {
//             if (WebSocketTransformer.isUpgradeRequest(req)) {
//               var socket = await WebSocketTransformer.upgrade(req);
//               _activeSockets.add(socket);
//               socket.listen((data) {
//                 final Uint8List frameData = data is Uint8List ? data : Uint8List.fromList(data);
//                 if (_recorder.isRecording) _recorder.saveFrame(frameData);
//                 if (mounted) {
//                   setState(() {
//                     _frame = frameData;
//                     _count++;
//                   });
//                 }
//               }, onDone: () => _activeSockets.remove(socket));
//             }
//           });
          
//           _aServer = await HttpServer.bind(InternetAddress.anyIPv4, 8889, shared: true);
//           print('--- Server listening on port 8889 ---');

//           _aServer!.listen((req) async {
//             if (WebSocketTransformer.isUpgradeRequest(req)) 
//             {
//               var socket = await WebSocketTransformer.upgrade(req);
//               _activeSockets.add(socket);
//               print('DEBUG: Audio Client Connected. Total clients: ${_activeSockets.length}');
//               socket.listen(
//                 (data) {
//                 Uint8List audioData = data is Uint8List ? data : Uint8List.fromList(data);
//                 int Aud= audioData.length;
//                 print("AudioData : $audioData"); 
//                 Int16List pcm16 = bytesToInt16(audioData);      
//                 _pushAudio(pcm16);        
//                 try {
//                     FlutterPcmSound.feed(PcmArrayInt16.fromList(pcm16));
//                   //FlutterPcmSound.feed(PcmArrayInt16.fromList(audioData));
//                 } catch (e) {
//                   debugPrint("Audio Feed Error: $e");
//                 }

//                   if (_recorder.isRecording) _recorder.saveAudio(pcm16);
//                 }, 
//                 onDone: () {
//                   _activeSockets.remove(socket);
//                   print('DEBUG: Audio Client Disconnected. Total clients: ${_activeSockets.length}');
//                   FlutterPcmSound.stop();
//                 },
//                 onError: (error) {
//                   print('DEBUG: WebSocket Error: $error');
//                 },
//               );
//             }
//           });
//         } 
//         catch (e) {
//           debugPrint("Server Error: $e");
//         }
//       }


                                    
//   /// Explicitly shuts down all streams and servers before popping
//   void _terminateAndExit() async 
//   {
//     // 1. Stop Recording if active
//     if (_recorder.isRecording) {
//       _recordTimer?.cancel();
//       _stopwatch.stop();
//       _recorder.isRecording = false;
     
//     }
//    FlutterPcmSound.stop();
//       FlutterPcmSound.release();
//     // 2. Stop Timers
//     _rssiTimer?.cancel();

//     // 3. Close WebSockets
//     // MODIFIED: Iterate over a copy to avoid concurrent modification during loop if onDone triggers
//     for (var socket in List.from(_activeSockets)) {
//       await socket.close();
//     }
//     _activeSockets.clear();

//     // 4. Shut down Servers
//     await _vServer?.close(force: true);
//     await _aServer?.close(force: true);

//     // 5. Release Audio
//     await FlutterPcmSound.release();

//     if (mounted) {
//       Navigator.pop(context);
//     }
//   }

//   void _toggleRecording() async {
//     if (_recorder.isRecording) {
//       _recordTimer?.cancel();
//       _stopwatch.stop();
//       setState(() => _recorder.isProcessing = true);
      
//       String? resultPath = await _recorder.stopAndExportMp4();
      
//       if (mounted) {
//         setState(() {
//           _recorder.isProcessing = false;
//           _recordDuration = "00:00";
//           _stopwatch.reset();
//         });

//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(resultPath != null ? "Saved to Gallery" : "Export Failed"),
//             backgroundColor: resultPath != null ? Colors.green : Colors.red,
//             behavior: SnackBarBehavior.floating,
//           )
//         );
//       }
//     } else {
//       await _recorder.startRecording();
//       _stopwatch.start();
//       _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
//         if (mounted) {
//           setState(() {
//             _recordDuration = _stopwatch.elapsed.inMinutes.toString().padLeft(2, '0') + ":" + 
//                              (_stopwatch.elapsed.inSeconds % 60).toString().padLeft(2, '0');
//           });
//         }
//       });
//       setState(() {});
//     }
//   }

//   void _startRssiPolling() 
//   {
//     _rssiTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
//       int? currentRssi = await WifiHandler.scanForSsid(widget.ssid);
//       if (mounted && currentRssi != null) setState(() => _rssi = currentRssi);
//     });
//   }

//   @override
//   void dispose() 
//   {
//     _rssiTimer?.cancel();
//     _recordTimer?.cancel();
//     super.dispose();
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,
//       extendBodyBehindAppBar: true,
//       body: Stack(
//         children: [
//           Positioned.fill(
//             child: _frame != null
//                 ? Image.memory(_frame!, gaplessPlayback: true, fit: BoxFit.contain)
//                 : const Center(child: CircularProgressIndicator(color: Colors.white24)),
//           ),

//           Positioned(
//             top: MediaQuery.of(context).padding.top + 10,
//             left: 20,
//             right: 20,
//             child: Row(
//               mainAxisAlignment: MainAxisAlignment.spaceBetween,
//               children: [
//                 Container(
//                   padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//                   decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
//                   child: Row(
//                     children: [
//                       Icon(Icons.sensors, size: 16, color: _rssi > -67 ? Colors.greenAccent : Colors.orange),
//                       const SizedBox(width: 6),
//                       Text("$_rssi dBm", style: const TextStyle(color: Colors.white, fontSize: 12)),
//                     ],
//                   ),
//                 ),

//                 // TERMINATE SERVER BUTTON
//                 GestureDetector(
//                   onTap: _terminateAndExit,
//                   child: Container(
//                     padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
//                     decoration: BoxDecoration(
//                       color: Colors.red.withOpacity(0.85),
//                       borderRadius: BorderRadius.circular(20),
//                       boxShadow: [const BoxShadow(color: Colors.black26, blurRadius: 4)],
//                     ),
//                     child: const Row(
//                       children: [
//                         Icon(Icons.power_settings_new, color: Colors.white, size: 18),
//                         SizedBox(width: 8),
//                         Text(
//                           "TERMINATE SERVER",
//                           style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),

//           if (_recorder.isRecording)
//             Positioned(
//               top: MediaQuery.of(context).padding.top + 60,
//               left: 0,
//               right: 0,
//               child: Center(
//                 child: Container(
//                   padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
//                   decoration: BoxDecoration(color: Colors.red.withOpacity(0.9), borderRadius: BorderRadius.circular(20)),
//                   child: Row(
//                     mainAxisSize: MainAxisSize.min,
//                     children: [
//                       const Icon(Icons.circle, color: Colors.white, size: 10),
//                       const SizedBox(width: 6),
//                       Text(_recordDuration, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
//                     ],
//                   ),
//                 ),
//               ),
//             ),

//           Positioned(
//             bottom: 40,
//             left: 0,
//             right: 0,
//             child: Column(
//               children: [
//                 if (_recorder.isProcessing)
//                   const Column(
//                     children: [
//                       CircularProgressIndicator(color: Colors.white),
//                       SizedBox(height: 15),
//                       Text("PROCESSING...", style: TextStyle(color: Colors.white, letterSpacing: 1.5, fontSize: 12)),
//                     ],
//                   )
//                 else
//                   GestureDetector(
//                     onTap: _toggleRecording,
//                     child: Container(
//                       height: 80,
//                       width: 80,
//                       decoration: BoxDecoration(
//                         shape: BoxShape.circle,
//                         border: Border.all(color: Colors.white, width: 4),
//                       ),
//                       child: Center(
//                         child: AnimatedContainer(
//                           duration: const Duration(milliseconds: 250),
//                           height: _recorder.isRecording ? 28 : 60,
//                           width: _recorder.isRecording ? 28 : 60,
//                           decoration: BoxDecoration(
//                             color: Colors.red,
//                             borderRadius: BorderRadius.circular(_recorder.isRecording ? 4 : 30),
//                           ),
//                         ),
//                       ),
//                     ),
//                   ),
//                 const SizedBox(height: 20),
//                 Text(
//                   "LIVE FEED • FRAMES: $_count",
//                   style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 10, fontWeight: FontWeight.bold),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

//================================================================================================
// import 'dart:async';
// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/material.dart';
// import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
// import 'wifi_handler.dart';
// import 'recording_handler.dart';

// class ServerScreen extends StatefulWidget {
//   final String ssid;
//   const ServerScreen({super.key, required this.ssid});

//   @override
//   State<ServerScreen> createState() => _ServerScreenState();
// }

// class _ServerScreenState extends State<ServerScreen> {
//   HttpServer? _vServer;
//   HttpServer? _aServer;
//   Uint8List? _frame;
//   int _count = 0;
//   int _rssi = 0;
//   Timer? _rssiTimer;
//   final List<WebSocket> _activeSockets = [];
//   final RecordingHandler _recorder = RecordingHandler();

//   Stopwatch _stopwatch = Stopwatch();
//   Timer? _recordTimer;
//   String _recordDuration = "00:00";

//   @override
//   void initState() {
//     super.initState();
//     _initAudio();
//     _startServers();
//     _startRssiPolling();
//   }

//   Future<void> _initAudio() async {
//     try {
//       // 32000Hz, Mono. 
//       await FlutterPcmSound.setup(sampleRate: 32000, channelCount: 1);
//       await FlutterPcmSound.setLogLevel(LogLevel.none);
//       debugPrint("Audio Setup Complete");
//     } catch (e) {
//       debugPrint("Audio Init Error: $e");
//     }
//   }

//   void _startServers() async {
//     try {
//       // Video Server (Port 8888)
//       _vServer = await HttpServer.bind(InternetAddress.anyIPv4, 8888, shared: true);
//       _vServer!.listen((req) async {
//         if (WebSocketTransformer.isUpgradeRequest(req)) {
//           var socket = await WebSocketTransformer.upgrade(req);
//           _activeSockets.add(socket);
//           socket.listen((data) {
//             final Uint8List frameData = data is Uint8List ? data : Uint8List.fromList(data);
//             if (_recorder.isRecording) _recorder.saveFrame(frameData);
//             if (mounted) {
//               setState(() {
//                 _frame = frameData;
//                 _count++;
//               });
//             }
//           }, onDone: () => _activeSockets.remove(socket));
//         }
//       });

//       // Audio Server (Port 8889)
//       _aServer = await HttpServer.bind(InternetAddress.anyIPv4, 8889, shared: true);
//       _aServer!.listen((req) async {
//         if (WebSocketTransformer.isUpgradeRequest(req)) {
//           var socket = await WebSocketTransformer.upgrade(req);
//           _activeSockets.add(socket);
//           socket.listen((data) {
//             final Uint8List audioData = data is Uint8List ? data : Uint8List.fromList(data);
            
//             // 1. Save for recording
//             if (_recorder.isRecording) _recorder.saveAudio(audioData);
            
//             // 2. Real-time Playback
//             // If bits per sample is 16, use PcmArrayInt16. 
//             // If it is 32-bit PCM, you would need a different feed method or conversion.
//             // Assuming 16-bit Int (s16le) based on standard ESP32/Camera streams.
//             try {
//               FlutterPcmSound.feed(PcmArrayInt16.fromList(audioData));
//             } catch (e) {
//               debugPrint("Audio Feed Error: $e");
//             }
            
//           }, onDone: () => _activeSockets.remove(socket));
//         }
//       });
//     } catch (e) {
//       debugPrint("Server Error: $e");
//     }
//   }

//   void _terminateAndExit() async {
//     if (_recorder.isRecording) _toggleRecording();
//     _rssiTimer?.cancel();
//     for (var socket in _activeSockets) { await socket.close(); }
//     await _vServer?.close(force: true);
//     await _aServer?.close(force: true);
//     await FlutterPcmSound.release();
//     if (mounted) Navigator.pop(context);
//   }

//   void _toggleRecording() async {
//     if (_recorder.isRecording) {
//       _recordTimer?.cancel();
//       _stopwatch.stop();
//       setState(() => _recorder.isProcessing = true);
//       String? resultPath = await _recorder.stopAndExportMp4();
//       if (mounted) {
//         setState(() {
//           _recorder.isProcessing = false;
//           _recordDuration = "00:00";
//           _stopwatch.reset();
//         });
//         ScaffoldMessenger.of(context).showSnackBar(SnackBar(
//           content: Text(resultPath != null ? "Saved: $resultPath" : "Export Failed"),
//           backgroundColor: resultPath != null ? Colors.green : Colors.red,
//         ));
//       }
//     } else {
//       await _recorder.startRecording();
//       _stopwatch.start();
//       _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
//         if (mounted) {
//           setState(() {
//             _recordDuration = "${_stopwatch.elapsed.inMinutes.toString().padLeft(2, '0')}:${(_stopwatch.elapsed.inSeconds % 60).toString().padLeft(2, '0')}";
//           });
//         }
//       });
//       setState(() {});
//     }
//   }

//   void _startRssiPolling() {
//     _rssiTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
//       int? currentRssi = await WifiHandler.scanForSsid(widget.ssid);
//       if (mounted && currentRssi != null) setState(() => _rssi = currentRssi);
//     });
//   }

//   @override
//   void dispose() {
//     _rssiTimer?.cancel();
//     _recordTimer?.cancel();
//     super.dispose();
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,
//       body: Stack(
//         children: [
//           Positioned.fill(
//             child: _frame != null
//                 ? Image.memory(_frame!, gaplessPlayback: true, fit: BoxFit.contain)
//                 : const Center(child: CircularProgressIndicator(color: Colors.white24)),
//           ),
//           // UI Overlay ... (omitted for brevity, keep your original UI here)
//           Positioned(
//             bottom: 40,
//             left: 0, right: 0,
//             child: Center(
//               child: FloatingActionButton(
//                 backgroundColor: Colors.red,
//                 onPressed: _toggleRecording,
//                 child: Icon(_recorder.isRecording ? Icons.stop : Icons.videocam),
//               ),
//             ),
//           )
//         ],
//       ),
//     );
//   }
// }

//===================================================================================================


//==============================================================
// import 'dart:async';
// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/material.dart';
// import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
// import 'wifi_handler.dart';
// import 'recording_handler.dart';

// class ServerScreen extends StatefulWidget {
//   final String ssid;
//   const ServerScreen({super.key, required this.ssid});

//   @override
//   State<ServerScreen> createState() => _ServerScreenState();
// }

// class _ServerScreenState extends State<ServerScreen> {
//   HttpServer? _vServer;
//   HttpServer? _aServer;
//   Uint8List? _frame;
//   int _count = 0;
//   int _rssi = 0;
//   Timer? _rssiTimer;
//   final List<WebSocket> _activeSockets = [];
//   final RecordingHandler _recorder = RecordingHandler();

//   // Recording Timer variables
//   Stopwatch _stopwatch = Stopwatch();
//   Timer? _recordTimer;
//   String _recordDuration = "00:00";

//   @override
//   void initState() {
//     super.initState();
//     _startServers();
//     _startRssiPolling();
//   }

//   void _startServers() async {
//     try {
//       await FlutterPcmSound.setup(sampleRate: 32000, channelCount: 1);
//       await FlutterPcmSound.setLogLevel(LogLevel.none);

//       // Video Server (Port 8888)
//       _vServer = await HttpServer.bind(InternetAddress.anyIPv4, 8888, shared: true);
//       _vServer!.listen((req) async {
//         if (WebSocketTransformer.isUpgradeRequest(req)) {
//           var socket = await WebSocketTransformer.upgrade(req);
//           _activeSockets.add(socket);
//           socket.listen((data) {
//             final Uint8List frameData = data is Uint8List ? data : Uint8List.fromList(data);
//             if (_recorder.isRecording) _recorder.saveFrame(frameData);
//             if (mounted) {
//               setState(() {
//                 _frame = frameData;
//                 _count++;
//               });
//             }
//           }, onDone: () => _activeSockets.remove(socket));
//         }
//       });

//       // Audio Server (Port 8889)
//       // _aServer = await HttpServer.bind(InternetAddress.anyIPv4, 8889, shared: true);
//       // _aServer!.listen((req) async {
//       //   if (WebSocketTransformer.isUpgradeRequest(req)) {
//       //     var socket = await WebSocketTransformer.upgrade(req);
//       //     _activeSockets.add(socket);
//       //     socket.listen((data) {
//       //       final Uint8List audioData = data is Uint8List ? data : Uint8List.fromList(data);
//       //       if (_recorder.isRecording) _recorder.saveAudio(audioData);
//       //       FlutterPcmSound.feed(PcmArrayInt16.fromList(audioData));
//       //     }, onDone: () => _activeSockets.remove(socket));
//       //   }
//       // });



//       _aServer = await HttpServer.bind(InternetAddress.anyIPv4, 8889, shared: true);
//       print('--- Server listening on port 8889 ---');

//       _aServer!.listen((req) async {
//         if (WebSocketTransformer.isUpgradeRequest(req)) {
//           var socket = await WebSocketTransformer.upgrade(req);
//           _activeSockets.add(socket);
          
//           print('DEBUG: Audio Client Connected. Total clients: ${_activeSockets.length}');

//           socket.listen(
//             (data) {
//               final Uint8List audioData = data is Uint8List ? data : Uint8List.fromList(data);
              
        

//               if (_recorder.isRecording) _recorder.saveAudio(audioData);
//               FlutterPcmSound.feed(PcmArrayInt16.fromList(audioData));
//             }, 
//             onDone: () {
//               _activeSockets.remove(socket);
//               print('DEBUG: Audio Client Disconnected. Total clients: ${_activeSockets.length}');
//             },
//             onError: (error) {
//               print('DEBUG: WebSocket Error: $error');
//             },
//           );
//         }
//       });







//     } catch (e) {
//       debugPrint("Server Error: $e");
//     }
//   }

//   /// Explicitly shuts down all streams and servers before popping
//   void _terminateAndExit() async {
//     // 1. Stop Recording if active
//     if (_recorder.isRecording) {
//       _recordTimer?.cancel();
//       _stopwatch.stop();
//       _recorder.isRecording = false;
//     }

//     // 2. Stop Timers
//     _rssiTimer?.cancel();

//     // 3. Close WebSockets
//     for (var socket in _activeSockets) {
//       await socket.close();
//     }
//     _activeSockets.clear();

//     // 4. Shut down Servers
//     await _vServer?.close(force: true);
//     await _aServer?.close(force: true);

//     // 5. Release Audio
//     await FlutterPcmSound.release();

//     if (mounted) {
//       Navigator.pop(context);
//     }
//   }

//   void _toggleRecording() async {
//     if (_recorder.isRecording) {
//       _recordTimer?.cancel();
//       _stopwatch.stop();
//       setState(() => _recorder.isProcessing = true);
      
//       String? resultPath = await _recorder.stopAndExportMp4();
      
//       if (mounted) {
//         setState(() {
//           _recorder.isProcessing = false;
//           _recordDuration = "00:00";
//           _stopwatch.reset();
//         });

//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(resultPath != null ? "Saved to Gallery" : "Export Failed"),
//             backgroundColor: resultPath != null ? Colors.green : Colors.red,
//             behavior: SnackBarBehavior.floating,
//           )
//         );
//       }
//     } else {
//       await _recorder.startRecording();
//       _stopwatch.start();
//       _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
//         if (mounted) {
//           setState(() {
//             _recordDuration = _stopwatch.elapsed.inMinutes.toString().padLeft(2, '0') + ":" + 
//                              (_stopwatch.elapsed.inSeconds % 60).toString().padLeft(2, '0');
//           });
//         }
//       });
//       setState(() {});
//     }
//   }

//   void _startRssiPolling() {
//     _rssiTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
//       int? currentRssi = await WifiHandler.scanForSsid(widget.ssid);
//       if (mounted && currentRssi != null) setState(() => _rssi = currentRssi);
//     });
//   }

//   @override
//   void dispose() {
//     _rssiTimer?.cancel();
//     _recordTimer?.cancel();
//     super.dispose();
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,
//       extendBodyBehindAppBar: true,
//       body: Stack(
//         children: [
//           Positioned.fill(
//             child: _frame != null
//                 ? Image.memory(_frame!, gaplessPlayback: true, fit: BoxFit.contain)
//                 : const Center(child: CircularProgressIndicator(color: Colors.white24)),
//           ),

//           Positioned(
//             top: MediaQuery.of(context).padding.top + 10,
//             left: 20,
//             right: 20,
//             child: Row(
//               mainAxisAlignment: MainAxisAlignment.spaceBetween,
//               children: [
//                 Container(
//                   padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//                   decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
//                   child: Row(
//                     children: [
//                       Icon(Icons.sensors, size: 16, color: _rssi > -67 ? Colors.greenAccent : Colors.orange),
//                       const SizedBox(width: 6),
//                       Text("$_rssi dBm", style: const TextStyle(color: Colors.white, fontSize: 12)),
//                     ],
//                   ),
//                 ),

//                 // TERMINATE SERVER BUTTON
//                 GestureDetector(
//                   onTap: _terminateAndExit,
//                   child: Container(
//                     padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
//                     decoration: BoxDecoration(
//                       color: Colors.red.withOpacity(0.85),
//                       borderRadius: BorderRadius.circular(20),
//                       boxShadow: [const BoxShadow(color: Colors.black26, blurRadius: 4)],
//                     ),
//                     child: const Row(
//                       children: [
//                         Icon(Icons.power_settings_new, color: Colors.white, size: 18),
//                         SizedBox(width: 8),
//                         Text(
//                           "TERMINATE SERVER",
//                           style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),

//           if (_recorder.isRecording)
//             Positioned(
//               top: MediaQuery.of(context).padding.top + 60,
//               left: 0,
//               right: 0,
//               child: Center(
//                 child: Container(
//                   padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
//                   decoration: BoxDecoration(color: Colors.red.withOpacity(0.9), borderRadius: BorderRadius.circular(20)),
//                   child: Row(
//                     mainAxisSize: MainAxisSize.min,
//                     children: [
//                       const Icon(Icons.circle, color: Colors.white, size: 10),
//                       const SizedBox(width: 6),
//                       Text(_recordDuration, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
//                     ],
//                   ),
//                 ),
//               ),
//             ),

//           Positioned(
//             bottom: 40,
//             left: 0,
//             right: 0,
//             child: Column(
//               children: [
//                 if (_recorder.isProcessing)
//                   const Column(
//                     children: [
//                       CircularProgressIndicator(color: Colors.white),
//                       SizedBox(height: 15),
//                       Text("PROCESSING...", style: TextStyle(color: Colors.white, letterSpacing: 1.5, fontSize: 12)),
//                     ],
//                   )
//                 else
//                   GestureDetector(
//                     onTap: _toggleRecording,
//                     child: Container(
//                       height: 80,
//                       width: 80,
//                       decoration: BoxDecoration(
//                         shape: BoxShape.circle,
//                         border: Border.all(color: Colors.white, width: 4),
//                       ),
//                       child: Center(
//                         child: AnimatedContainer(
//                           duration: const Duration(milliseconds: 250),
//                           height: _recorder.isRecording ? 28 : 60,
//                           width: _recorder.isRecording ? 28 : 60,
//                           decoration: BoxDecoration(
//                             color: Colors.red,
//                             borderRadius: BorderRadius.circular(_recorder.isRecording ? 4 : 30),
//                           ),
//                         ),
//                       ),
//                     ),
//                   ),
//                 const SizedBox(height: 20),
//                 Text(
//                   "LIVE FEED • FRAMES: $_count",
//                   style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 10, fontWeight: FontWeight.bold),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }