import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../constants/app_theme.dart';
import '../database/app_database.dart';
import '../utils/csv_export_formatter.dart';
import 'device_permission_service.dart';

enum FileExportStatus {
  saved,
  cancelled,
  permissionDenied,
  unsupported,
  failed,
}

class FileExportResult {
  final FileExportStatus status;
  final String message;
  final String? savedPath;

  const FileExportResult({
    required this.status,
    required this.message,
    this.savedPath,
  });
}

class FileExportService {
  final DevicePermissionService _permissionService;

  FileExportService({required DevicePermissionService permissionService})
      : _permissionService = permissionService;

  String _fileDateTag() => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

  Future<FileExportResult> exportProductsCsv(List<Product> products) async {
    if (products.isEmpty) {
      return const FileExportResult(
        status: FileExportStatus.failed,
        message: 'Belum ada data barang untuk diekspor.',
      );
    }

    final content = '\uFEFF${CsvExportFormatter.buildProductsCsv(products)}';
    return _saveTextFile(
      dialogTitle: 'Simpan Laporan Stok (CSV)',
      fileName: 'stok_kelontong_${_fileDateTag()}.csv',
      extension: 'csv',
      content: content,
    );
  }

  Future<FileExportResult> exportTransactionsCsv(
    List<Transaction> transactions,
  ) async {
    if (transactions.isEmpty) {
      return const FileExportResult(
        status: FileExportStatus.failed,
        message: 'Belum ada riwayat transaksi untuk diekspor.',
      );
    }

    final content =
        '\uFEFF${CsvExportFormatter.buildTransactionsCsv(transactions)}';
    return _saveTextFile(
      dialogTitle: 'Simpan Riwayat Transaksi (CSV)',
      fileName: 'transaksi_kelontong_${_fileDateTag()}.csv',
      extension: 'csv',
      content: content,
    );
  }

  Future<FileExportResult> exportReceiptText({
    required String invoiceNumber,
    required String receiptContent,
  }) {
    final safeName = invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return _saveTextFile(
      dialogTitle: 'Simpan Struk Belanja (TXT)',
      fileName: 'struk_$safeName.txt',
      extension: 'txt',
      content: receiptContent,
    );
  }

  Future<FileExportResult> _saveTextFile({
    required String dialogTitle,
    required String fileName,
    required String extension,
    required String content,
  }) async {
    if (kIsWeb) {
      return const FileExportResult(
        status: FileExportStatus.unsupported,
        message:
            'Penyimpanan berkas langsung ke perangkat tidak didukung di browser ini.',
      );
    }

    try {
      final bytes = Uint8List.fromList(utf8.encode(content));
      final outputPath = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [extension],
        bytes: bytes,
      );

      if (outputPath == null || outputPath.trim().isEmpty) {
        return const FileExportResult(
          status: FileExportStatus.cancelled,
          message: 'Penyimpanan berkas dibatalkan oleh pengguna.',
        );
      }

      if (!_permissionService.isMobilePlatform) {
        final file = File(outputPath);
        await file.writeAsBytes(bytes, flush: true);
      }

      return FileExportResult(
        status: FileExportStatus.saved,
        message: 'Berkas "$fileName" berhasil disimpan.',
        savedPath: outputPath,
      );
    } on MissingPluginException {
      return const FileExportResult(
        status: FileExportStatus.unsupported,
        message: 'Perangkat ini tidak mendukung penyimpanan berkas lokal.',
      );
    } on UnsupportedError {
      return const FileExportResult(
        status: FileExportStatus.unsupported,
        message: 'Platform ini tidak mendukung dialog penyimpanan berkas.',
      );
    } on FileSystemException catch (e) {
      return FileExportResult(
        status: FileExportStatus.permissionDenied,
        message:
            'Akses penyimpanan ditolak atau folder tidak dapat ditulis (${e.message}).',
      );
    } on PlatformException catch (e) {
      final lower = '${e.code} ${e.message}'.toLowerCase();
      if (lower.contains('permission') || lower.contains('denied')) {
        return const FileExportResult(
          status: FileExportStatus.permissionDenied,
          message:
              'Izin penyimpanan berkas ditolak. Pilih folder lain atau aktifkan izin di Pengaturan.',
        );
      }
      return FileExportResult(
        status: FileExportStatus.failed,
        message: 'Gagal menyimpan berkas: ${e.message ?? e.code}',
      );
    } catch (_) {
      return const FileExportResult(
        status: FileExportStatus.failed,
        message: 'Terjadi kendala saat menyimpan berkas. Silakan coba lagi.',
      );
    }
  }

  Future<void> showExportFeedback(
    BuildContext context,
    FileExportResult result,
  ) async {
    if (!context.mounted) return;

    if (result.status == FileExportStatus.permissionDenied) {
      await _permissionService.showPermissionFeedback(
        context,
        featureName: 'Penyimpanan Berkas',
        reason: result.message,
        result: DevicePermissionResult.permanentlyDenied,
      );
      return;
    }

    if (result.status == FileExportStatus.unsupported) {
      await _permissionService.showPermissionFeedback(
        context,
        featureName: 'Penyimpanan Berkas',
        reason: result.message,
        result: DevicePermissionResult.unsupported,
      );
      return;
    }

    final color = switch (result.status) {
      FileExportStatus.saved => AppTheme.successColor,
      FileExportStatus.cancelled => Colors.blueGrey.shade700,
      _ => AppTheme.warningColor,
    };

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: color,
        ),
      );
  }
}

final fileExportServiceProvider = Provider<FileExportService>((ref) {
  return FileExportService(
    permissionService: ref.watch(devicePermissionServiceProvider),
  );
});
