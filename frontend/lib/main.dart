import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: HomePage()),
);

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _indexAktif = 0;

  final List<Widget> _halaman = const [
    BarangPage(),
    MahasiswaPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack menjaga state tiap halaman agar tidak reload ulang saat pindah tab
      body: IndexedStack(
        index: _indexAktif,
        children: _halaman,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _indexAktif,
        onTap: (index) {
          setState(() {
            _indexAktif = index;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.inventory_2_outlined),
            activeIcon: Icon(Icons.inventory_2),
            label: 'Barang',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.school_outlined),
            activeIcon: Icon(Icons.school),
            label: 'Mahasiswa',
          ),
        ],
      ),
    );
  }
}

const apiUrl = 'http://127.0.0.1:8000/barang.php';
const mahasiswaApiUrl = 'http://127.0.0.1:8000/mahasiswa.php';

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

Future<dynamic> kirimRequestJson(
  http.Client client,
  String baseUrl,
  String method, {
  Map<String, String>? queryParameters,
  Map<String, dynamic>? body,
}) async {
  final uri = Uri.parse(baseUrl).replace(queryParameters: queryParameters);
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

class BarangApi {
  final http.Client client;
  BarangApi(this.client);

  Future<dynamic> request(
    String method, {
    int? id,
    Map<String, dynamic>? body,
  }) => kirimRequestJson(
    client,
    apiUrl,
    method,
    queryParameters: id == null ? null : {'id': '$id'},
    body: body,
  );

  Future<List<Barang>> semua() async {
    final data = await request('GET');
    if (data is! List) throw ApiException('Format daftar tidak sesuai');
    return data.map((x) => Barang.fromJson(x as Map<String, dynamic>)).toList();
  }

  Future<void> tambah(String kode, String nama, int stok) async {
    await request('POST', body: {'kode': kode, 'nama': nama, 'stok': stok});
  }

  Future<void> ubah(Barang barang, String kode, String nama, int stok) async {
    await request(
      'PUT',
      id: barang.id,
      body: {'kode': kode, 'nama': nama, 'stok': stok},
    );
  }

  Future<void> ubahStok(Barang barang, int stok) async {
    await request('PATCH', id: barang.id, body: {'stok': stok});
  }

  Future<void> hapus(Barang barang) async {
    await request('DELETE', id: barang.id);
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

  Future<void> bukaForm({Barang? barang}) async {
    final hasil = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => BarangFormPage(barang: barang)),
    );
    if (hasil == null || !mounted) return;
    await aksi(
      () => barang == null
          ? api.tambah(
              hasil['kode'] as String,
              hasil['nama'] as String,
              hasil['stok'] as int,
            )
          : api.ubah(
              barang,
              hasil['kode'] as String,
              hasil['nama'] as String,
              hasil['stok'] as int,
            ),
    );
  }

  Future<void> tambahSatuStok(Barang barang) async {
    await aksi(() => api.ubahStok(barang, barang.stok + 1));
  }

  Future<void> konfirmasiHapus(Barang barang) async {
    final setuju = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus barang?'),
        content: Text('Hapus ${barang.nama}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (setuju == true) await aksi(() => api.hapus(barang));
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
                          trailing: Wrap(
                            spacing: 1,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit),
                                tooltip: "Edit",
                                onPressed: () => bukaForm(barang: b),
                              ),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline),
                                tooltip: "Tambah stok",
                                onPressed: () => tambahSatuStok(b),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: "Hapus",
                                onPressed: () => konfirmasiHapus(b),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => bukaForm(),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class MahasiswaFormPage extends StatefulWidget {
  final Mahasiswa? mahasiswa;
  const MahasiswaFormPage({super.key, this.mahasiswa});

  @override
  State<MahasiswaFormPage> createState() => _MahasiswaFormPageState();
}

class _MahasiswaFormPageState extends State<MahasiswaFormPage> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController nim;
  late final TextEditingController nama;
  late final TextEditingController prodi;
  late final TextEditingController fakultas;
  late final TextEditingController angkatan;
  late final TextEditingController foto;

  @override
  void initState() {
    super.initState();
    final m = widget.mahasiswa;
    nim = TextEditingController(text: m?.nim ?? '');
    nama = TextEditingController(text: m?.nama ?? '');
    prodi = TextEditingController(text: m?.prodi ?? '');
    fakultas = TextEditingController(text: m?.fakultas ?? '');
    angkatan = TextEditingController(text: m?.angkatan.toString() ?? '');
    foto = TextEditingController(text: m?.foto ?? '');
  }

  @override
  void dispose() {
    nim.dispose();
    nama.dispose();
    prodi.dispose();
    fakultas.dispose();
    angkatan.dispose();
    foto.dispose();
    super.dispose();
  }

  String? wajibIsi(String? v, String label, int maks) {
    final teks = v?.trim() ?? '';
    if (teks.isEmpty) return '$label wajib diisi';
    if (teks.length > maks) return '$label maksimal $maks karakter';
    return null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.mahasiswa == null ? 'Tambah Mahasiswa' : 'Edit Mahasiswa',
      ),
    ),
    body: Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: nim,
            enabled: widget.mahasiswa == null,
            decoration: const InputDecoration(labelText: 'NIM'),
            validator: (v) => wajibIsi(v, 'NIM', 20),
          ),
          TextFormField(
            controller: nama,
            decoration: const InputDecoration(labelText: 'Nama'),
            validator: (v) => wajibIsi(v, 'Nama', 120),
          ),
          TextFormField(
            controller: prodi,
            decoration: const InputDecoration(labelText: 'Prodi'),
            validator: (v) => wajibIsi(v, 'Prodi', 100),
          ),
          TextFormField(
            controller: fakultas,
            decoration: const InputDecoration(labelText: 'Fakultas'),
            validator: (v) => wajibIsi(v, 'Fakultas', 100),
          ),
          TextFormField(
            controller: angkatan,
            decoration: const InputDecoration(labelText: 'Angkatan'),
            keyboardType: TextInputType.number,
            validator: (v) {
              final tahun = int.tryParse(v?.trim() ?? '');
              if (tahun == null || tahun < 1901 || tahun > 2155) {
                return 'Angkatan harus bilangan bulat 1901-2155';
              }
              return null;
            },
          ),
          TextFormField(
            controller: foto,
            decoration: const InputDecoration(
              labelText: 'Foto (opsional)',
              hintText: 'URL foto',
            ),
            validator: (v) {
              final teks = v?.trim() ?? '';
              if (teks.length > 255) return 'URL foto maksimal 255 karakter';
              return null;
            },
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              final urlFoto = foto.text.trim();
              Navigator.pop(context, {
                'nim': nim.text.trim(),
                'nama': nama.text.trim(),
                'prodi': prodi.text.trim(),
                'fakultas': fakultas.text.trim(),
                'angkatan': int.parse(angkatan.text.trim()),
                'foto': urlFoto.isEmpty ? null : urlFoto,
              });
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}

class BarangFormPage extends StatefulWidget {
  final Barang? barang;
  const BarangFormPage({super.key, this.barang});
  @override
  State<BarangFormPage> createState() => _BarangFormPageState();
}

class _BarangFormPageState extends State<BarangFormPage> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController kode;
  late final TextEditingController nama;
  late final TextEditingController stok;
  @override
  void initState() {
    super.initState();
    kode = TextEditingController(text: widget.barang?.kode ?? '');
    nama = TextEditingController(text: widget.barang?.nama ?? '');
    stok = TextEditingController(text: widget.barang?.stok.toString() ?? '0');
  }

  @override
  void dispose() {
    kode.dispose();
    nama.dispose();
    stok.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.barang == null ? 'Tambah Barang' : 'Edit Barang'),
    ),
    body: Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: kode,
            decoration: const InputDecoration(labelText: 'Kode'),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Kode wajib diisi' : null,
          ),
          TextFormField(
            controller: nama,
            decoration: const InputDecoration(labelText: 'Nama'),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Nama wajib diisi' : null,
          ),
          TextFormField(
            controller: stok,
            decoration: const InputDecoration(labelText: 'Stok'),
            keyboardType: TextInputType.number,
            validator: (v) => int.tryParse(v ?? '') == null || int.parse(v!) < 0
                ? 'Stok harus bilangan bulat >= 0'
                : null,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(context, {
                'kode': kode.text.trim(),
                'nama': nama.text.trim(),
                'stok': int.parse(stok.text),
              });
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}

class Mahasiswa {
  final String nim;
  final String nama;
  final String prodi;
  final String fakultas;
  final int angkatan;
  final String? foto;

  const Mahasiswa({
    required this.nim,
    required this.nama,
    required this.prodi,
    required this.fakultas,
    required this.angkatan,
    this.foto,
  });

  factory Mahasiswa.fromJson(Map<String, dynamic> json) => Mahasiswa(
    nim: json['nim'] as String,
    nama: json['nama'] as String,
    prodi: json['prodi'] as String,
    fakultas: json['fakultas'] as String,
    angkatan: int.parse(json['angkatan'].toString()),
    foto: json['foto'] as String?,
  );
}

class MahasiswaApi {
  final http.Client client;
  MahasiswaApi(this.client);

  Future<dynamic> request(
    String method, {
    String? nim,
    Map<String, dynamic>? body,
  }) => kirimRequestJson(
    client,
    mahasiswaApiUrl,
    method,
    queryParameters: nim == null ? null : {'nim': nim},
    body: body,
  );

  Future<List<Mahasiswa>> semua() async {
    final data = await request('GET');
    if (data is! List) throw ApiException('Format daftar tidak sesuai');
    return data
        .map((x) => Mahasiswa.fromJson(x as Map<String, dynamic>))
        .toList();
  }

  Future<void> tambah({
    required String nim,
    required String nama,
    required String prodi,
    required String fakultas,
    required int angkatan,
    String? foto,
  }) async {
    await request(
      'POST',
      body: {
        'nim': nim,
        'nama': nama,
        'prodi': prodi,
        'fakultas': fakultas,
        'angkatan': angkatan,
        if (foto != null && foto.isNotEmpty) 'foto': foto,
      },
    );
  }

  Future<void> ubah(
    Mahasiswa mahasiswa, {
    required String nama,
    required String prodi,
    required String fakultas,
    required int angkatan,
    String? foto,
  }) async {
    await request(
      'PUT',
      nim: mahasiswa.nim,
      body: {
        'nim': mahasiswa.nim,
        'nama': nama,
        'prodi': prodi,
        'fakultas': fakultas,
        'angkatan': angkatan,
        'foto': foto,
      },
    );
  }

  Future<void> ubahFoto(Mahasiswa mahasiswa, String? foto) async {
    await request(
      'PUT',
      nim: mahasiswa.nim,
      body: {
        'nim': mahasiswa.nim,
        'nama': mahasiswa.nama,
        'prodi': mahasiswa.prodi,
        'fakultas': mahasiswa.fakultas,
        'angkatan': mahasiswa.angkatan,
        'foto': foto,
      },
    );
  }

  Future<void> hapus(Mahasiswa mahasiswa) async {
    await request('DELETE', nim: mahasiswa.nim);
  }
}

class MahasiswaPage extends StatefulWidget {
  const MahasiswaPage({super.key});

  @override
  State<MahasiswaPage> createState() => _MahasiswaPageState();
}

class _MahasiswaPageState extends State<MahasiswaPage> {
  final MahasiswaApi api = MahasiswaApi(http.Client());
  List<Mahasiswa> daftar = [];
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

  Future<void> bukaForm({Mahasiswa? mahasiswa}) async {
    final hasil = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => MahasiswaFormPage(mahasiswa: mahasiswa),
      ),
    );
    if (hasil == null || !mounted) return;
    await aksi(
      () => mahasiswa == null
          ? api.tambah(
              nim: hasil['nim'] as String,
              nama: hasil['nama'] as String,
              prodi: hasil['prodi'] as String,
              fakultas: hasil['fakultas'] as String,
              angkatan: hasil['angkatan'] as int,
              foto: hasil['foto'] as String?,
            )
          : api.ubah(
              mahasiswa,
              nama: hasil['nama'] as String,
              prodi: hasil['prodi'] as String,
              fakultas: hasil['fakultas'] as String,
              angkatan: hasil['angkatan'] as int,
              foto: hasil['foto'] as String?,
            ),
    );
  }

  Future<void> ubahFotoCepat(Mahasiswa m) async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => _UbahFotoDialog(fotoAwal: m.foto),
    );
    if (url == null || !mounted) return;
    await aksi(() => api.ubahFoto(m, url.isEmpty ? null : url));
  }

  Future<void> konfirmasiHapus(Mahasiswa m) async {
    final setuju = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus mahasiswa?'),
        content: Text('Hapus ${m.nama} (${m.nim})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (setuju == true) await aksi(() => api.hapus(m));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Data Mahasiswa')),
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
                      final m = daftar[i];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundImage:
                                m.foto != null && m.foto!.isNotEmpty
                                    ? NetworkImage(m.foto!)
                                    : null,
                            child: m.foto == null || m.foto!.isEmpty
                                ? const Icon(Icons.person)
                                : null,
                          ),
                          title: Text(m.nama),
                          subtitle: Text(
                            '${m.nim} | ${m.prodi} - ${m.fakultas} (${m.angkatan})',
                          ),
                          trailing: Wrap(
                            spacing: 1,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit),
                                tooltip: "Edit",
                                onPressed: () => bukaForm(mahasiswa: m),
                              ),
                              IconButton(
                                icon: const Icon(Icons.photo_camera_outlined),
                                tooltip: "Edit foto",
                                onPressed: () => ubahFotoCepat(m),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: "Hapus",
                                onPressed: () => konfirmasiHapus(m),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: bukaForm,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _UbahFotoDialog extends StatefulWidget {
  final String? fotoAwal;
  const _UbahFotoDialog({this.fotoAwal});

  @override
  State<_UbahFotoDialog> createState() => _UbahFotoDialogState();
}

class _UbahFotoDialogState extends State<_UbahFotoDialog> {
  late final TextEditingController controller;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: widget.fotoAwal ?? '');
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit Foto Profil'),
    content: TextField(
      controller: controller,
      decoration: const InputDecoration(
        labelText: 'URL foto',
        hintText: 'Kosongkan untuk menghapus foto',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          final teks = controller.text.trim();
          if (teks.length > 255) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('URL foto maksimal 255 karakter')),
            );
            return;
          }
          Navigator.pop(context, teks);
        },
        child: const Text('Simpan'),
      ),
    ],
  );
}
