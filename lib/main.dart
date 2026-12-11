import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

void main() => runApp(const FreeCallApp());

class FreeCallApp extends StatelessWidget {
  const FreeCallApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FREECALL',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101114),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD6AD55),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const CallHome(),
    );
  }
}

class CallHome extends StatefulWidget {
  const CallHome({super.key});

  @override
  State<CallHome> createState() => _CallHomeState();
}

class _CallHomeState extends State<CallHome> {
  RTCPeerConnection? _peer;
  MediaStream? _localStream;
  final _codeController = TextEditingController();
  String _myCode = '';
  String _status = 'جاهز للاتصال';
  bool _busy = false;
  bool _muted = false;
  bool _speaker = true;

  final Map<String, dynamic> _configuration = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  String _encode(String value) =>
      base64Url.encode(utf8.encode(value)).replaceAll('=', '');

  String _decode(String value) {
    final normalized = value.trim().replaceAll(' ', '');
    final padded = normalized.padRight(
      normalized.length + ((4 - normalized.length % 4) % 4),
      '=',
    );
    return utf8.decode(base64Url.decode(padded));
  }

  Future<void> _prepare() async {
    if (_peer != null) return;
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': false,
    });
    final peer = await createPeerConnection(_configuration);
    for (final track in stream.getAudioTracks()) {
      await peer.addTrack(track, stream);
    }
    peer.onConnectionState = (state) {
      if (!mounted) return;
      setState(() {
        _status = switch (state) {
          RTCPeerConnectionState.RTCPeerConnectionStateConnected => 'متصل',
          RTCPeerConnectionState.RTCPeerConnectionStateConnecting => 'جارٍ الاتصال…',
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected => 'انقطع الاتصال',
          RTCPeerConnectionState.RTCPeerConnectionStateFailed => 'فشل الاتصال',
          RTCPeerConnectionState.RTCPeerConnectionStateClosed => 'انتهت المكالمة',
          _ => _status,
        };
      });
    };
    _localStream = stream;
    _peer = peer;
  }

  Future<String> _waitForIce() async {
    final peer = _peer!;
    for (var i = 0; i < 30; i++) {
      final description = await peer.getLocalDescription();
      if (description?.sdp != null &&
          (description!.sdp!.contains('a=candidate:') ||
              description.sdp!.contains('a=end-of-candidates'))) {
        return description.sdp!;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return (await peer.getLocalDescription())?.sdp ?? '';
  }

  Future<void> _createCall() async {
    if (_busy) return;
    setState(() { _busy = true; _status = 'جارٍ إنشاء الاتصال…'; });
    try {
      await _prepare();
      final offer = await _peer!.createOffer();
      await _peer!.setLocalDescription(offer);
      final sdp = await _waitForIce();
      final description = jsonEncode({'type': 'offer', 'sdp': sdp});
      setState(() {
        _myCode = _encode(description);
        _status = 'أرسل رمز الاتصال للطرف الآخر';
      });
    } catch (e) {
      setState(() => _status = 'تعذر إنشاء الاتصال: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _answerCall() async {
    if (_busy || _codeController.text.trim().isEmpty) return;
    setState(() { _busy = true; _status = 'جارٍ تجهيز الرد…'; });
    try {
      final data = jsonDecode(_decode(_codeController.text)) as Map<String, dynamic>;
      if (data['type'] != 'offer' || data['sdp'] is! String) {
        throw const FormatException('رمز اتصال غير صحيح');
      }
      await _prepare();
      await _peer!.setRemoteDescription(
        RTCSessionDescription(data['sdp'] as String, 'offer'),
      );
      final answer = await _peer!.createAnswer();
      await _peer!.setLocalDescription(answer);
      final sdp = await _waitForIce();
      setState(() {
        _myCode = _encode(jsonEncode({'type': 'answer', 'sdp': sdp}));
        _status = 'أرسل رمز الرد إلى صاحب الاتصال';
      });
    } catch (e) {
      setState(() => _status = 'تعذر قبول الرمز: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyAnswer() async {
    try {
      final data = jsonDecode(_decode(_codeController.text)) as Map<String, dynamic>;
      if (data['type'] != 'answer' || data['sdp'] is! String || _peer == null) {
        throw const FormatException('رمز الرد غير صالح أو لم تبدأ اتصالاً');
      }
      await _peer!.setRemoteDescription(
        RTCSessionDescription(data['sdp'] as String, 'answer'),
      );
      setState(() => _status = 'تم استلام الرد؛ جارٍ ربط المكالمة…');
    } catch (e) {
      setState(() => _status = 'تعذر تطبيق الرد: $e');
    }
  }

  Future<void> _endCall() async {
    final tracks = _localStream?.getTracks() ?? <MediaStreamTrack>[];
    for (final track in tracks) {
      track.stop();
    }
    await _localStream?.dispose();
    await _peer?.close();
    _localStream = null;
    _peer = null;
    _myCode = '';
    _muted = false;
    if (mounted) setState(() => _status = 'انتهت المكالمة');
  }

  void _toggleMute() {
    final tracks = _localStream?.getAudioTracks() ?? [];
    if (tracks.isEmpty) return;
    setState(() {
      _muted = !_muted;
      for (final track in tracks) {
        track.enabled = !_muted;
      }
    });
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _myCode));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم نسخ الرمز')),
      );
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    unawaited(_endCall());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD6AD55);
    return Scaffold(
      appBar: AppBar(
        title: const Text('FREECALL', style: TextStyle(
          color: gold, fontWeight: FontWeight.bold, letterSpacing: 2,
        )),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 22),
            const Icon(Icons.call, size: 72, color: gold),
            const SizedBox(height: 14),
            const Text('مكالمات صوتية مباشرة', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_status, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _busy ? null : _createCall,
              icon: const Icon(Icons.add_call),
              label: const Text('إنشاء مكالمة'),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _codeController,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'رمز الاتصال أو الرد',
                hintText: 'الصق الرمز الذي أرسله الطرف الآخر هنا',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _answerCall,
              icon: const Icon(Icons.call_received),
              label: const Text('قبول اتصال'),
            ),
            OutlinedButton.icon(
              onPressed: _applyAnswer,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('تطبيق رمز الرد'),
            ),
            if (_myCode.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('رمزك للمشاركة', style: TextStyle(color: gold)),
              SelectableText(_myCode, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _copyCode,
                icon: const Icon(Icons.copy),
                label: const Text('نسخ الرمز'),
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(child: OutlinedButton.icon(
                  onPressed: _toggleMute,
                  icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                  label: Text(_muted ? 'تشغيل المايك' : 'كتم المايك'),
                )),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(
                  onPressed: () async {
                    _speaker = !_speaker;
                    await Helper.setSpeakerphoneOn(_speaker);
                    if (mounted) setState(() {});
                  },
                  icon: Icon(_speaker ? Icons.volume_up : Icons.hearing),
                  label: Text(_speaker ? 'مكبر الصوت' : 'سماعة الهاتف'),
                )),
              ],
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _endCall,
              icon: const Icon(Icons.call_end, color: Colors.redAccent),
              label: const Text('إنهاء المكالمة',
                  style: TextStyle(color: Colors.redAccent)),
            ),
            const SizedBox(height: 18),
            const Text(
              'ملاحظة: يتطلب هذا الإصدار تبادل الرموز يدوياً. الاتصال المباشر قد لا يعمل على بعض الشبكات دون خادم ترحيل TURN.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
