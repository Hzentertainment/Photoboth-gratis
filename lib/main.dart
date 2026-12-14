import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

late List<CameraDescription> cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: BoothPage(),
  ));
}

class BoothPage extends StatefulWidget {
  const BoothPage({super.key});
  @override
  State<BoothPage> createState() => _BoothPageState();
}

class _BoothPageState extends State<BoothPage> {
  late CameraController _controller;
  bool _ready = false;
  bool _busy = false;
  int _count = 0;
  int _shot = 0;

  @override
  void initState() {
    super.initState();
    final cam = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );
    _controller = CameraController(cam, ResolutionPreset.high,
        enableAudio: false);
    _controller.initialize().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  Future<void> _startSession() async {
    setState(() => _busy = true);
    final photos = <XFile>[];

    for (int i = 0; i < 4; i++) {
      setState(() => _shot = i + 1);
      for (int s = 3; s > 0; s--) {
        setState(() => _count = s);
        await Future.delayed(const Duration(seconds: 1));
      }
      setState(() => _count = 0);
      photos.add(await _controller.takePicture());
    }

    setState(() => _shot = 0);
    final path = await _buildStrip(photos);

    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ResultPage(path: path)),
    );
  }

  Future<String> _buildStrip(List<XFile> photos) async {
    const cell = 600; // ukuran tiap foto (persegi)
    const pad = 30;
    const footer = 120;
    final width = cell + pad * 2;
    final height = pad + photos.length * (cell + pad) + footer;

    final strip = img.Image(width: width, height: height);
    img.fill(strip, color: img.ColorRgb8(255, 255, 255));

    for (int i = 0; i < photos.length; i++) {
      var im = img.decodeImage(await File(photos[i].path).readAsBytes())!;
      im = img.bakeOrientation(im);
      // potong tengah jadi persegi
      final side = im.width < im.height ? im.width : im.height;
      im = img.copyCrop(im,
          x: (im.width - side) ~/ 2,
          y: (im.height - side) ~/ 2,
          width: side,
          height: side);
      im = img.copyResize(im, width: cell, height: cell);
      im = img.flipHorizontal(im); // efek cermin kamera depan
      img.compositeImage(strip, im, dstX: pad, dstY: pad + i * (cell + pad));
    }

    img.drawString(strip, 'Photobooth Gratis',
        font: img.arial24, x: pad, y: height - footer + 40);

    final dir = await getTemporaryDirectory();
    final out = '${dir.path}/strip_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(out).writeAsBytes(img.encodeJpg(strip, quality: 90));
    return out;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        alignment: Alignment.center,
        children: [
          CameraPreview(_controller),
          if (_count > 0)
            Text('$_count',
                style: const TextStyle(
                    fontSize: 160,
                    color: Colors.white,
                    fontWeight: FontWeight.bold)),
          if (_shot > 0)
            Positioned(
              top: 60,
              child: Text('Foto $_shot / 4',
                  style: const TextStyle(fontSize: 24, color: Colors.white)),
            ),
          if (_busy && _shot == 0)
            const CircularProgressIndicator(),
          Positioned(
            bottom: 40,
            child: ElevatedButton(
              onPressed: _busy ? null : _startSession,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Text('MULAI', style: TextStyle(fontSize: 20)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ResultPage extends StatelessWidget {
  final String path;
  const ResultPage({super.key, required this.path});

  Future<void> _save(BuildContext context) async {
    try {
      await Gal.requestAccess();
      await Gal.putImage(path);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tersimpan ke galeri!')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hasil')),
      body: Column(
        children: [
          Expanded(child: Image.file(File(path))),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton(
                    onPressed: () => _save(context),
                    child: const Text('Simpan ke Galeri')),
                OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Ulangi')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}