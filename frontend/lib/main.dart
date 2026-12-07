import 'dart:convert';

import 'package:flutter/material.dart';

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: BarangPage()),
);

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

class BarangPage extends StatelessWidget {
  const BarangPage({super.key});

  @override
  Widget build(BuildContext context) {
    // JSON lokal untuk memahami model sebelum komunikasi HTTP.
    const jsonLokal = '[{"id":1,"kode":"B001","nama":"Laptop","stok":5}]';
    final daftar = (jsonDecode(jsonLokal) as List)
        .map((item) => Barang.fromJson(item as Map<String, dynamic>))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Inventaris Laboratorium')),
      body: ListView.builder(
        itemCount: daftar.length,
        itemBuilder: (context, index) {
          final barang = daftar[index];
          return ListTile(
            title: Text(barang.nama),
            subtitle: Text('${barang.kode} | Stok: ${barang.stok}'),
          );
        },
      ),
    );
  }
}
