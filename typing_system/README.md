# Typing System

Modul mandiri untuk request makanan dengan mengetik. Tidak memakai mouse dan tidak
memakai InputMap. Scheduler terpisah menentukan kapan request dimulai.

## File

- `food_requests.gd` — data request makanan.
- `typing_system.gd` — logic + UI request. Jangan ubah untuk integrasi.
- `TypingSystem.tscn` — scene UI modul. Root ada di group `typing_system`.
- `request_scheduler.gd` — penjadwal request.
- `RequestScheduler.tscn` — node scheduler.
- `typing_test.gd` — logic test scene.
- `TypingTest.tscn` — test scene lengkap.

## Cara membuka dan menjalankan test

1. Buka project di Godot 4.7.
2. Di panel FileSystem, buka folder `typing_system`.
3. Double-click `TypingTest.tscn`.
4. Tekan **F6** (Run Current Scene) atau tombol play dengan ikon scene.
5. Di panel debug kanan bawah:
   - Klik salah satu tombol `0 ... 9` untuk memulai request.
   - Ketik huruf dengan keyboard. Spasi ditampilkan sebagai `␣`.
   - Klik `Cancel Current Request` untuk membatalkan.
   - `Start/Stop/Pause Scheduler` menguji scheduler.
6. Panel kiri adalah BreathingSystem dengan `breath_key = Shift` khusus test ini.
   Tekan Shift untuk napas; Space hanya untuk mengetik saat request aktif.

Test scene memakai nilai cepat: first delay 2 detik, interval 2–4 detik,
drain oxygen 0.5/detik, choking dimatikan. Nilai default scheduler tetap
10 detik sebelum kata pertama dan cooldown 20–35 detik.

## Aturan input

- Hanya `_unhandled_key_input`.
- Saat state `TYPING`, hanya huruf fisik a–z dan Space yang dikonsumsi.
- Huruf dibaca dari `physical_keycode`, jadi Shift+A tetap dianggap `a`.
- Saat `IDLE` atau `RESULT`, tidak ada key yang dikonsumsi.
- Echo (key held) dan key release diabaikan.
- Backspace tidak didukung. Salah huruf/Space = satu mistake, progress tidak maju.
- `breath_key` harus Left Shift di game asli. Jangan biarkan Space.

## API typing

Signal:

```gdscript
request_started(index: int, text: String)
request_succeeded(index: int)
request_failed(index: int, reason: String) # "timeout" / "too_many_mistakes"
mistake_made(count: int, max_mistakes: int)
time_changed(time_left: float, time_total: float)
idle_entered
```

Function:

```gdscript
start_request(index: int) -> bool
cancel_request() -> void
is_active() -> bool
get_state_name() -> String # "idle" / "typing" / "result"
```

`start_request()` mengembalikan `false` kalau masih aktif. `cancel_request()`
tidak mengirim succeeded/failed, tetapi tetap mengirim `idle_entered` kalau
sebelumnya aktif.

## API scheduler

Signal:

```gdscript
next_request_scheduled(seconds: float, index: int) # index di REQUESTS
```

Function:

```gdscript
start()
stop()
reset()
set_paused(value: bool)
is_running() -> bool
is_paused() -> bool
get_success_count() -> int
get_next_index() -> int # indeks request acak berikutnya
get_time_until_next() -> float
```

Scheduler mencari `TypingSystem` lewat group `typing_system` kalau export
`typing_system` kosong. Kalau mau eksplisit, drag node TypingSystem ke slot
`Typing System` di Inspector scheduler.

## Integrasi ke Scene/main.tscn (sudah terpasang)

Di branch ini modul sudah dipasang ke main:

1. `TypingSystem` dan `RequestScheduler` ada sebagai child root, sebelum
   `GameOverOverlay`, jadi overlay game over tetap di atas.
2. `BreathingHUD` memakai `breath_key = Shift`. Teks hint breathing membaca
   key dari `breath_key`, jadi otomatis menulis `SHIFT`.
3. `Script/main.gd` menyambungkan `request_started` (naikkan drain) dan
   `idle_entered` (reset drain), lalu memanggil `_scheduler.start()`.
4. `typing_drain_multiplier` (default 1.5) bisa diubah di Inspector root MAIN.

Cara mencoba main:

1. Buka `Scene/main.tscn`, tekan **F6**.
2. Tunggu 10 detik (`first_request_delay_seconds`) sampai request makanan acak pertama.
3. Selesaikan atau gagalkan request. Cooldown 20–35 detik baru dimulai setelah
   request selesai.
4. Scheduler memilih request dari `REQUESTS` secara acak sejak awal dan terus
   mengirim request tanpa batas.
5. Shift untuk breathing, Space untuk mengetik saat request aktif.
6. Escape tetap kembali ke menu.

Untuk testing cepat, turunkan `first_request_delay_seconds` dan
`min_interval_seconds` / `max_interval_seconds` di node RequestScheduler.

Kalau modul dipasang di scene lain, sambungkan dengan pola yang sama:

```gdscript
@onready var _typing: TypingSystem = $TypingSystem
@onready var _scheduler: RequestScheduler = $RequestScheduler

func _ready() -> void:
	_typing.request_started.connect(_on_typing_request_started)
	_typing.idle_entered.connect(_on_typing_idle)
	_scheduler.start()

func _on_typing_request_started(_index: int, _text: String) -> void:
	set_drain_multiplier(1.5)

func _on_typing_idle() -> void:
	set_drain_multiplier(1.0)
```

Kalau eating mechanic berjalan, panggil `_scheduler.set_paused(true)` lalu
`set_paused(false)` setelah selesai. Scheduler tidak menyentuh typing selain
lewat API publik.

## Tuning

TypingSystem (Inspector):

| Variable | Default | Efek |
|---|---:|---|
| `seconds_per_char` | 0.5 | Naik = waktu lebih longgar; turun = lebih menegangkan |
| `buffer_seconds` | 3.0 | Naik = tambahan waktu tetap; turun = lebih ketat |
| `max_mistakes` | 3 | Naik = lebih toleran; 0 = salah sekali langsung gagal |
| `ui_position` | (40, 184) | Posisi kiri-atas panel di layar |
| `fade_seconds` | 0.15 | Durasi fade-in dan fade-out; 0 = langsung |
| `result_display_seconds` | 1.4 | Lama pesan sukses/gagal sebelum idle |

RequestScheduler (Inspector):

| Variable | Default | Efek |
|---|---:|---|
| `auto_start` | false | true = scheduler mulai sendiri saat scene load |
| `first_request_delay_seconds` | 10 | Jeda sebelum request pertama |
| `min_interval_seconds` | 20 | Batas bawah jeda antar request |
| `max_interval_seconds` | 35 | Batas atas jeda antar request |
| `repeat_food_on_fail` | true | true = request sama diulang; false = pilih request acak lain |

Data (`food_requests.gd`): `time_override` 0.0 = pakai hitungan otomatis.
Isi > 0 untuk waktu khusus request itu (detik).

## Checklist manual

- Saat scene load: panel request tidak terlihat, typing idle, scheduler stopped.
- Klik request 0: panel muncul, timer jalan, sentence tampil.
- Ketik benar: huruf yang sudah diketik hijau zaitun redup, karakter berikutnya disorot.
- Salah huruf/Space: mistake bertambah, progress tidak maju.
- Salah mencapai `max_mistakes` (atau salah pertama saat nilainya 0): `request_failed` reason `too_many_mistakes`.
- Diamkan sampai waktu habis: `request_failed` reason `timeout`.
- Sukses/gagal: pesan tampil, lalu panel hilang dan `idle_entered`.
- Cancel: panel memudar lalu hilang, tidak ada succeeded/failed.
- Start request saat aktif: ditolak (`start_request` false).
- Tekan Shift saat request aktif: breathing bereaksi, mistake typing tidak bertambah.
- Tekan Space saat request aktif: typing bereaksi, breathing tidak bereaksi.
- Tekan Escape saat request aktif: tidak dikonsumsi typing.
- Tahan huruf: tidak ada repeat.
- Drag mouse di atas panel typing/breathing: eye drag area tetap menerima.
- Scheduler start: request pertama setelah delay; tidak pernah menimpa request aktif.
- `repeat_food_on_fail` true: request yang sama diulang setelah gagal.
- `repeat_food_on_fail` false: request acak baru dipilih setelah gagal.
- Scheduler memilih request makanan secara acak dari request pertama dan terus
  berjalan sampai dihentikan.
- Pause scheduler: countdown berhenti; resume melanjutkan.

## Catatan

- Modul tidak memanggil sistem lain. Semua efek ke gameplay lewat signal.
- Modul tidak memakai InputMap dan tidak bergantung pada breathing.
- Semua Control modul memakai `mouse_filter = IGNORE` dan tidak mengambil focus.
- Panel memakai posisi tetap dari `ui_position`; tidak ada posisi atau perataan acak saat request mulai.
- Teks request wajib lowercase a-z dan spasi; karakter lain tidak bisa diketik.
- Scheduler memilih setiap request dari `REQUESTS` secara acak dan tidak
  memilih request yang sama dua kali berturut-turut selama ada alternatif.
  Jika `repeat_food_on_fail = true`, request yang gagal memang diulang.
