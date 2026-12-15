// =============================================================
// BUKU PENGHUBUNG DIGITAL - Entry Point
// =============================================================
import 'package:flutter/material.dart';
import 'package:digital_book_connect/config/api_config.dart';
import 'package:digital_book_connect/screens/home/home_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConfig.init();
  runApp(const MyApp());
}

// Kumpulan warna agar mudah diubah dari satu tempat
class AppColors {
  static const Color primary = Color(0xFF2F6B4F); // hijau tua (judul & tombol)
  static const Color primaryLight = Color(0xFFE4EFE7); // hijau muda (lingkaran ikon)
  // Kartu menu & kartu yang bisa diketuk memakai `primary` dengan teks putih (6,3:1).
  // Teks sekunder di atasnya: putih 85% (5:1; white70 hanya 4:1)
  static const Color textOnPrimaryMuted = Color(0xD9FFFFFF);
  // Kartu informasi (bukan tombol) & lingkaran tombol profil: hijau muda tegas
  static const Color primarySoft = Color(0xFFCCE4D4);
  // Teks sekunder di atas primarySoft (textGrey hanya 4,1:1 di sana, ini 5,9:1)
  static const Color textOnSoft = Color(0xFF46544C);
  static const Color accent = Color(0xFF8FC1A0); // hijau daun pada logo
  static const Color background = Color(0xFFF7F9F7); // latar belakang
  static const Color textDark = Color(0xFF26332C);
  static const Color textGrey = Color(0xFF5E6B64);
  static const Color divider = Color(0xFFDDE5DF);
  static const Color blob = Color(0x262F6B4F); // hijau transparan 15%
  static const Color blobSoft = Color(0x142F6B4F); // hijau transparan 8%
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Buku Penghubung Digital',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        scaffoldBackgroundColor: AppColors.background,
      ),
      home: const HomePage(),
    );
  }
}