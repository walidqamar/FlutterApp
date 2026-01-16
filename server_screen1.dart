import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';

/*
  Complete server-side Flutter screen that:
  1) Accepts WebSocket PCM16 audio (little-endian)
  2) Plays audio in real time using FlutterPcmSound
  3) Optionally saves PCM samples

  Assumptions:
  - TTGO / ESP32 already sends TRUE 16-bit PCM
  - Sample rate = 32000 Hz
  - Mono channel
*/

class ServerScreen extends StatefulWidget
{
    const ServerScreen({Key? key}) : super(key: key);

    @override
    State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen>
{
    HttpServer? _server;
    final Set<WebSocket> _activeSockets = {};

    bool _audioReady = false;
    bool _isRecording = false;

    final List<int> _recordedPcmBytes = [];

    @override
    void initState()  /* Initialize audio + websocket server */
    {
        super.initState();
        _initAudio();
        _startServer();
    }

    @override
    void dispose()  /* Cleanup */
    {
        for (final s in _activeSockets)
        {
            s.close();
        }
        _activeSockets.clear();
        _server?.close(force: true);
        FlutterPcmSound.stop();
        super.dispose();
    }

    /* ------------------------------------------------------------ */
    /* Audio setup                                                   */
    /* ------------------------------------------------------------ */

    Future<void> _initAudio() async
    {
        try
        {
            await FlutterPcmSound.setup(
                sampleRate: 32000,
                channelCount: 1,
            );

            await FlutterPcmSound.setLogLevel(LogLevel.none);

            FlutterPcmSound.play();   // start stream ONCE

            _audioReady = true;
            debugPrint('Audio initialized');
        }
        catch (e)
        {
            debugPrint('Audio init error: $e');
        }
    }

    /* ------------------------------------------------------------ */
    /* WebSocket server                                              */
    /* ------------------------------------------------------------ */

    Future<void> _startServer() async
    {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, 8080);
        debugPrint('WebSocket server started on port 8080');

        _server!.listen((HttpRequest req) async
        {
            if (!WebSocketTransformer.isUpgradeRequest(req))
            {
                req.response
                  ..statusCode = HttpStatus.forbidden
                  ..close();
                return;
            }

            final WebSocket socket = await WebSocketTransformer.upgrade(req);
            _activeSockets.add(socket);

            debugPrint('Audio client connected. Total: ${_activeSockets.length}');

            socket.listen(
                (data)
                {
                    if (!_audioReady) return;

                    final Uint8List audioBytes =
                        data is Uint8List ? data : Uint8List.fromList(data);

                    // reinterpret bytes as signed 16-bit samples
                    final Int16List pcm16 = _bytesToInt16(audioBytes);

                    // play audio
                    FlutterPcmSound.feed(
                        PcmArrayInt16.fromList(pcm16)
                    );

                    // optional recording
                    if (_isRecording)
                    {
                        _recordedPcmBytes.addAll(audioBytes);
                    }
                },
                onDone: ()
                {
                    _activeSockets.remove(socket);
                    debugPrint('Client disconnected. Total: ${_activeSockets.length}');
                },
                onError: (e)
                {
                    debugPrint('WebSocket error: $e');
                },
            );
        });
    }

    /* ------------------------------------------------------------ */
    /* Utilities                                                     */
    /* ------------------------------------------------------------ */

    Int16List _bytesToInt16(Uint8List bytes)  /* Zero-copy conversion */
    {
        return bytes.buffer.asInt16List(
            bytes.offsetInBytes,
            bytes.lengthInBytes ~/ 2,
        );
    }

    /* ------------------------------------------------------------ */
    /* UI                                                           */
    /* ------------------------------------------------------------ */

    @override
    Widget build(BuildContext context)
    {
        return Scaffold(
            appBar: AppBar(
                title: const Text('PCM16 Audio Server'),
            ),
            body: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text('Connected clients: ${_activeSockets.length}'),
                        const SizedBox(height: 16),
                        Row(
                            children: [
                                ElevatedButton(
                                    onPressed: ()
                                    {
                                        setState(() => _isRecording = true);
                                    },
                                    child: const Text('Start Recording'),
                                ),
                                const SizedBox(width: 12),
                                ElevatedButton(
                                    onPressed: () async
                                    {
                                        setState(() => _isRecording = false);
                                        await _saveRecording();
                                    },
                                    child: const Text('Stop & Save'),
                                ),
                            ],
                        ),
                    ],
                ),
            ),
        );
    }

    /* ------------------------------------------------------------ */
    /* Save PCM to file                                              */
    /* ------------------------------------------------------------ */

    Future<void> _saveRecording() async
    {
        if (_recordedPcmBytes.isEmpty) return;

        final File file = File('/storage/emulated/0/Download/audio.pcm');
        await file.writeAsBytes(_recordedPcmBytes, flush: true);

        debugPrint('Saved PCM file: ${file.path}');
        _recordedPcmBytes.clear();
    }
}
