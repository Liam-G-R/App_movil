import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    print('Error obteniendo camaras: $e');
  }
  runApp(const TachoApp());
}

class TachoApp extends StatelessWidget {
  const TachoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tacho AI MVP',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const CameraScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  bool _isCameraInitialized = false;
  bool _isUploading = false;
  String _resultText = "Apunta al residuo y toma la foto";
  
  // ==========================================
  // ⚠️ CONFIGURACIÓN DE IP ⚠️
  // Si usas un emulador Android, deja "10.0.2.2"
  // Si usas tu celular físico en la misma red Wi-Fi, 
  // pon la IP de tu computadora (ej. "192.168.1.55")
  final String backendUrl = "http://10.240.162.162:8000/api/analizar-foto";
  // ==========================================

  @override
  void initState() {
    super.initState();
    _requestPermissionsAndInitCamera();
  }

  Future<void> _requestPermissionsAndInitCamera() async {
    await Permission.camera.request();
    if (cameras.isNotEmpty) {
      _controller = CameraController(
        cameras[0], 
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await _controller!.initialize();
      if (mounted) {
        setState(() {
          _isCameraInitialized = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _takePictureAndSend() async {
    if (!_controller!.value.isInitialized || _isUploading) return;

    setState(() {
      _isUploading = true;
      _resultText = "Analizando foto con IA...";
    });

    try {
      final XFile picture = await _controller!.takePicture();
      final bytes = await File(picture.path).readAsBytes();
      final String base64Image = "data:image/jpeg;base64," + base64Encode(bytes);

      final response = await http.post(
        Uri.parse(backendUrl),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"imagen_base64": base64Image}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          String tacho = data['es_reciclable'] == true ? "AMARILLO" : "NEGRO";
          String tipo = data['es_reciclable'] == true ? "reciclable" : "no reciclable";
          _resultText = "✅ ¡Es ${data['tipo_residuo']} $tipo!\n👉 Por favor, tíralo en el TACHO $tacho.";
        });
      } else {
        setState(() {
          _resultText = "❌ Error del servidor: ${response.statusCode}";
        });
      }
    } catch (e) {
      setState(() {
        _resultText = "❌ Error de conexión.\nAsegúrate que el backend corre y la IP es correcta.\n$e";
      });
    } finally {
      setState(() {
        _isUploading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isCameraInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('TachoAI - Escanear', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.green.shade600, width: 4),
              ),
              clipBehavior: Clip.hardEdge,
              child: AspectRatio(
                aspectRatio: _controller!.value.aspectRatio,
                child: CameraPreview(_controller!),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16.0),
            margin: const EdgeInsets.symmetric(horizontal: 16.0),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            width: double.infinity,
            child: Text(
              _resultText,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(bottom: 32.0),
            child: FloatingActionButton.extended(
              onPressed: _isUploading ? null : _takePictureAndSend,
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
              icon: _isUploading 
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                  : const Icon(Icons.camera_alt),
              label: Text(_isUploading ? "Analizando..." : "Identificar Residuo", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          )
        ],
      ),
    );
  }
}
