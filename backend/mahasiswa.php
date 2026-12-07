<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';

// Khusus pengembangan lokal Flutter Web pada port 3000.
$origin = $_SERVER['HTTP_ORIGIN'] ?? '';
if ($origin === 'http://localhost:3000' || $origin === 'http://127.0.0.1:3000') {
    header('Access-Control-Allow-Origin: ' . $origin);
    header('Vary: Origin');
}
header('Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');
header('Content-Type: application/json; charset=utf-8');
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') { http_response_code(204); exit; }

function jawab(int $status, mixed $data = null): never {
    http_response_code($status);
    if ($status !== 204) echo json_encode($data, JSON_UNESCAPED_UNICODE);
    exit;
}
function bodyJson(): array {
    $raw = file_get_contents('php://input');
    try { $data = json_decode($raw, true, 512, JSON_THROW_ON_ERROR); }
    catch (JsonException $e) { jawab(400, ['error' => 'JSON tidak valid']); }
    if (!is_array($data) || array_is_list($data)) {
        jawab(400, ['error' => 'Body harus berupa objek JSON']);
    }
    return $data;
}
function validasi(array $data, bool $lengkap, bool $izinkanNim): array {
    $izin = ['nama', 'prodi', 'fakultas', 'angkatan', 'foto'];
    if ($izinkanNim) array_unshift($izin, 'nim');
    foreach (array_keys($data) as $key) {
        if (!in_array($key, $izin, true)) jawab(422, ['error' => 'Atribut tidak dikenal: ' . $key]);
    }
    $wajib = ['nama', 'prodi', 'fakultas', 'angkatan'];
    if ($izinkanNim) array_unshift($wajib, 'nim');
    if ($lengkap) {
        foreach ($wajib as $key) {
            if (!array_key_exists($key, $data)) jawab(422, ['error' => "Atribut {$key} wajib diisi"]);
        }
    }
    if (!$lengkap && !$data) jawab(422, ['error' => 'Isi setidaknya satu atribut']);

    $panjang = ['nim' => 20, 'nama' => 120, 'prodi' => 100, 'fakultas' => 100];
    foreach ($panjang as $key => $maks) {
        if (array_key_exists($key, $data)) {
            if (!is_string($data[$key]) || trim($data[$key]) === '') {
                jawab(422, ['error' => "{$key} harus berupa teks yang tidak kosong"]);
            }
            $data[$key] = trim($data[$key]);
            if (strlen($data[$key]) > $maks) jawab(422, ['error' => "{$key} terlalu panjang"]);
        }
    }

    if (array_key_exists('angkatan', $data)) {
        if (!is_int($data['angkatan']) || $data['angkatan'] < 1901 || $data['angkatan'] > 2155) {
            jawab(422, ['error' => 'angkatan harus bilangan bulat antara 1901 dan 2155']);
        }
    }

    if (array_key_exists('foto', $data)) {
        if ($data['foto'] !== null && !is_string($data['foto'])) {
            jawab(422, ['error' => 'foto harus berupa teks atau null']);
        }
        if (is_string($data['foto'])) {
            $data['foto'] = trim($data['foto']);
            if ($data['foto'] === '') $data['foto'] = null;
            elseif (strlen($data['foto']) > 255) jawab(422, ['error' => 'foto terlalu panjang']);
        }
    }
    return $data;
}

$method = $_SERVER['REQUEST_METHOD'];
$nimRaw = $_GET['nim'] ?? null;
if ($nimRaw !== null && (!is_string($nimRaw) || trim($nimRaw) === '')) {
    jawab(400, ['error' => 'nim harus berupa teks yang tidak kosong']);
}
$nim = $nimRaw === null ? null : trim($nimRaw);
try {
    $pdo = database();
    if ($method === 'GET') {
        if ($nim === null) {
            $rows = $pdo->query('SELECT nim, nama, prodi, fakultas, angkatan, foto FROM mahasiswa ORDER BY nim ASC')->fetchAll();
            jawab(200, $rows);
        }
        $stmt = $pdo->prepare('SELECT nim, nama, prodi, fakultas, angkatan, foto FROM mahasiswa WHERE nim = ?');
        $stmt->execute([$nim]);
        $row = $stmt->fetch();
        if (!$row) jawab(404, ['error' => 'Mahasiswa tidak ditemukan']);
        jawab(200, $row);
    }
    if ($method === 'POST') {
        if ($nim !== null) jawab(400, ['error' => 'POST tidak menggunakan nim pada URL']);
        $d = validasi(bodyJson(), true, true);
        $stmt = $pdo->prepare('INSERT INTO mahasiswa (nim, nama, prodi, fakultas, angkatan, foto) VALUES (?, ?, ?, ?, ?, ?)');
        $stmt->execute([$d['nim'], $d['nama'], $d['prodi'], $d['fakultas'], $d['angkatan'], $d['foto'] ?? null]);
        jawab(201, [
            'nim' => $d['nim'],
            'nama' => $d['nama'],
            'prodi' => $d['prodi'],
            'fakultas' => $d['fakultas'],
            'angkatan' => $d['angkatan'],
            'foto' => $d['foto'] ?? null,
        ]);
    }
    if ($method === 'PUT') {
        if ($nim === null) jawab(400, ['error' => 'PUT membutuhkan nim']);
        $d = validasi(bodyJson(), true, true);
        if ($d['nim'] !== $nim) jawab(422, ['error' => 'nim pada body harus sama dengan nim pada URL']);
        $stmt = $pdo->prepare('UPDATE mahasiswa SET nama=?, prodi=?, fakultas=?, angkatan=?, foto=? WHERE nim=?');
        $stmt->execute([$d['nama'], $d['prodi'], $d['fakultas'], $d['angkatan'], $d['foto'] ?? null, $nim]);
        $check = $pdo->prepare('SELECT nim, nama, prodi, fakultas, angkatan, foto FROM mahasiswa WHERE nim=?');
        $check->execute([$nim]);
        $row = $check->fetch();
        if (!$row) jawab(404, ['error' => 'Mahasiswa tidak ditemukan']);
        jawab(200, $row);
    }
    if ($method === 'PATCH') {
        if ($nim === null) jawab(400, ['error' => 'PATCH membutuhkan nim']);
        $d = validasi(bodyJson(), false, false);
        // Nama kolom hanya berasal dari daftar izin validasi.
        $set = implode(', ', array_map(fn($k) => "{$k} = ?", array_keys($d)));
        $stmt = $pdo->prepare("UPDATE mahasiswa SET {$set} WHERE nim = ?");
        $stmt->execute([...array_values($d), $nim]);
        $check = $pdo->prepare('SELECT nim, nama, prodi, fakultas, angkatan, foto FROM mahasiswa WHERE nim=?');
        $check->execute([$nim]);
        $row = $check->fetch();
        if (!$row) jawab(404, ['error' => 'Mahasiswa tidak ditemukan']);
        jawab(200, $row);
    }
    if ($method === 'DELETE') {
        if ($nim === null) jawab(400, ['error' => 'DELETE membutuhkan nim']);
        $stmt = $pdo->prepare('DELETE FROM mahasiswa WHERE nim=?');
        $stmt->execute([$nim]);
        if ($stmt->rowCount() === 0) jawab(404, ['error' => 'Mahasiswa tidak ditemukan']);
        jawab(204);
    }
    jawab(405, ['error' => 'Method tidak didukung']);
} catch (PDOException $e) {
    if (($e->errorInfo[1] ?? null) === 1062) {
        jawab(409, ['error' => 'NIM sudah digunakan']);
    }
    error_log($e->getMessage());
    jawab(500, ['error' => 'Gangguan database pada server']);
}
