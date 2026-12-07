import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: BarangPage()),
);

const apiUrl = 'http://127.0.0.1:8000/barang.php';

class Barang {
  final int id;
  final String kode;
  final String nama;
  final int stok;

  const Barang({
    required this.id,
    required this.kode,
    required this.nama,
    required this.stok,
  });

  factory Barang.fromJson(Map<String, dynamic> json) => Barang(
    id: (json['id'] as num).toInt(),
    kode: json['kode'] as String,
    nama: json['nama'] as String,
    stok: (json['stok'] as num).toInt(),
  );
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

class BarangApi {
  final http.Client client;
  BarangApi(this.client);

  Future<dynamic> request(
    String method, {
    int? id,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(apiUrl)
        .replace(queryParameters: id == null ? null : {'id': '$id'});
    late http.Response response;
    try {
      response = await client
          .send(
            http.Request(method, uri)
              ..headers['Content-Type'] = 'application/json'
              ..body = body == null ? '' : jsonEncode(body),
          )
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      throw ApiException('Tidak dapat menghubungi server: $e');
    }
    dynamic data;
    if (response.body.isNotEmpty) {
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw ApiException('Respons server bukan JSON yang valid');
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final pesan = data is Map ? data['error']?.toString() : null;
      throw ApiException(
        'HTTP ${response.statusCode}: ${pesan ?? 'Permintaan gagal'}',
      );
    }
    return data;
  }

  Future<List<Barang>> semua() async {
    final data = await request('GET');
    if (data is! List) throw ApiException('Format daftar tidak sesuai');
    return data.map((x) => Barang.fromJson(x as Map<String, dynamic>)).toList();
  }
}

class BarangPage extends StatefulWidget {
  const BarangPage({super.key});
  @override
  State<BarangPage> createState() => _BarangPageState();
}

class _BarangPageState extends State<BarangPage> {
  final BarangApi api = BarangApi(http.Client());
  List<Barang> daftar = [];
  bool loading = false;
  String? pesanError;

  @override
  void initState() {
    super.initState();
    muat();
  }

  @override
  void dispose() {
    api.client.close();
    super.dispose();
  }

  Future<void> muat() async {
    setState(() {
      loading = true;
      pesanError = null;
    });
    try {
      final hasil = await api.semua();
      if (!mounted) return;
      setState(() => daftar = hasil);
    } catch (e) {
      if (!mounted) return;
      setState(() => pesanError = '$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> aksi(Future<void> Function() fn) async {
    try {
      await fn();
      if (!mounted) return;
      await muat();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inventaris Laboratorium')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Expanded(child: Text('Data dari PHP + MySQL')),
                IconButton(
                  onPressed: loading ? null : muat,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          if (pesanError != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                pesanError!,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          Expanded(
            child: daftar.isEmpty
                ? Center(
                    child: Text(
                      loading
                          ? 'Memuat...'
                          : 'Belum ada data atau gagal dimuat',
                    ),
                  )
                : ListView.builder(
                    itemCount: daftar.length,
                    itemBuilder: (context, i) {
                      final b = daftar[i];
                      return Card(
                        child: ListTile(
                          title: Text(b.nama),
                          subtitle: Text('${b.kode} | Stok: ${b.stok}'),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
