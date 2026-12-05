# Typing System

Panel mandiri untuk giliran dialog pemain. Teks target ditentukan oleh
`Script/dialogue_episode_01.gd`; pemain harus mengetik balasan sebelum dialog
dokter berlanjut. Tidak ada dialog acak atau scheduler.

## File

- `typing_system.gd` — UI, input, timer, dan hasil giliran pemain.
- `TypingSystem.tscn` — scene panel dialog pemain.
- `typing_test.gd` / `TypingTest.tscn` — scene untuk menguji panel secara mandiri.

## Menjalankan test

1. Buka project di Godot 4.7.
2. Buka `typing_system/TypingTest.tscn`, lalu tekan **F6**.
3. Klik tombol dialog di panel kanan bawah, lalu ketik teks target.
4. Klik **Cancel Current Dialogue** untuk membatalkan tes.

Panel kiri adalah BreathingSystem. Klik dan tahan tombol refill untuk mengisi
oksigen.

## Integrasi

`DialogueReader` membaca line dengan `"player_input": true`, menyembunyikan
dialog biasa, lalu memulai panel pemain menggunakan speaker dan teks pada
episode. Dialog berlanjut setelah pemain berhasil mengetik teks. Jika gagal,
pesan hasil ditampilkan lalu giliran yang sama dicoba kembali.
Panel pemain berada di belakang layer mata; kotak dialog dokter tetap berada
di atasnya.

```gdscript
start_dialogue(index: int, speaker: String, text: String,
		time_override: float = 0.0) -> bool
```

`time_override` bernilai `0.0` untuk menggunakan timer otomatis berdasarkan
panjang teks. Hanya huruf lowercase a-z dan spasi yang bisa diketik.

## Signal

```gdscript
dialogue_started(index: int, text: String)
dialogue_succeeded(index: int)
dialogue_failed(index: int, reason: String) # "timeout" / "too_many_mistakes"
mistake_made(count: int, max_mistakes: int)
time_changed(time_left: float, time_total: float)
idle_entered
```

## Pengaturan

| Variable | Default | Efek |
|---|---:|---|
| `seconds_per_char` | 0.5 | Waktu per karakter |
| `buffer_seconds` | 3.0 | Waktu tambahan |
| `max_mistakes` | 3 | Batas salah ketik |
| `ui_position` | (256, 96) | Posisi panel |
| `fade_seconds` | 0.15 | Durasi fade-in |
| `result_display_seconds` | 1.4 | Lama pesan hasil sebelum lanjut |
