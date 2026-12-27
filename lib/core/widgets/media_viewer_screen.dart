import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../theme/app_theme.dart';

/// Downloads an image from [url] and saves it to the device gallery (with a
/// documents-directory fallback when gallery access is unavailable).
Future<String> downloadImageToDevice(String url) async {
  final response = await http.get(Uri.parse(url));
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception('Download failed (${response.statusCode}).');
  }
  final bytes = response.bodyBytes;
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final name = 'LoveHub_$stamp';

  try {
    var granted = await Gal.hasAccess(toAlbum: true);
    if (!granted) {
      granted = await Gal.requestAccess(toAlbum: true);
    }
    if (!granted) {
      throw Exception('Gallery access was not granted.');
    }
    await Gal.putImageBytes(bytes, album: 'LoveHub', name: name);
    return 'Saved to your gallery in the LoveHub album.';
  } catch (_) {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/$name.jpg');
    await file.writeAsBytes(bytes, flush: true);
    return 'Saved to ${file.path}';
  }
}

/// Full-screen image viewer with pinch-zoom and a download action.
class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({
    super.key,
    required this.imageUrl,
    this.title,
    this.imageBytes,
  });

  final String imageUrl;
  final String? title;
  final Uint8List? imageBytes;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  bool _downloading = false;

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final message = await downloadImageToDevice(widget.imageUrl);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not download this image. Please retry.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = (widget.title ?? '').trim();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withOpacity(0.55),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          title.isEmpty ? 'Photo' : title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Download image',
            onPressed: _downloading ? null : _download,
            icon: _downloading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded, color: Colors.white),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: widget.imageBytes != null
              ? Image.memory(
                  widget.imageBytes!,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => _brokenImage(),
                )
              : Image.network(
                  widget.imageUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    final total = progress.expectedTotalBytes;
                    final value = total == null || total == 0
                        ? null
                        : progress.cumulativeBytesLoaded / total;
                    return SizedBox(
                      width: 64,
                      height: 64,
                      child: Center(
                        child: CircularProgressIndicator(
                          value: value,
                          color: AppColors.primaryLight,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    );
                  },
                  errorBuilder: (_, __, ___) => _brokenImage(),
                ),
        ),
      ),
    );
  }

  Widget _brokenImage() {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
        SizedBox(height: 10),
        Text(
          'Could not load this image',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    );
  }
}

/// Opens the full-screen viewer for an image URL.
Future<void> openMediaViewer(
  BuildContext context, {
  required String imageUrl,
  String? title,
}) {
  if (imageUrl.trim().isEmpty) return Future.value();
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MediaViewerScreen(imageUrl: imageUrl, title: title),
    ),
  );
}
