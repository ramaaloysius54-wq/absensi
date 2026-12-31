import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import '../data/repository.dart';
import 'ui.dart';

Uint8List compressProof(Uint8List input) {
  final decoded = img.decodeImage(input);
  require(decoded != null, 'Format tidak didukung. Pilih JPEG atau PNG.');
  var image = img.bakeOrientation(decoded!);
  image.exif = img.ExifData();
  for (final size in [1280, 1024, 800, 640]) {
    if (image.width > size || image.height > size) {
      image = image.width >= image.height
          ? img.copyResize(image, width: size)
          : img.copyResize(image, height: size);
    }
    final bytes = img.encodeJpg(image, quality: 79);
    if (bytes.length <= maxImage) return bytes;
  }
  throw const Problem('Foto terlalu besar. Ambil ulang foto.');
}

Future<Evidence?> takePicture({
  required bool fromCamera,
  bool selfie = false,
}) async {
  final x = await ImagePicker().pickImage(
    source: fromCamera ? ImageSource.camera : ImageSource.gallery,
    preferredCameraDevice: selfie ? CameraDevice.front : CameraDevice.rear,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 90,
    requestFullMetadata: false,
  );
  if (x == null) return null;
  try {
    require(await x.length() <= 12 * 1024 * 1024, 'Pilih foto maksimal 12 MB.');
    return Evidence(await compute(compressProof, await x.readAsBytes()), false);
  } finally {
    final temp = await getTemporaryDirectory();
    if (x.path.startsWith('${temp.path}/')) {
      try {
        await File(x.path).delete();
      } on FileSystemException catch (_) {
        /* Picker may clean up first. */
      }
    }
  }
}

Future<Evidence?> choosePdf() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf'],
  );
  if (result == null) return null;
  try {
    final selected = result.files.single;
    require(
      selected.size <= maxPdf && selected.path != null,
      'Pilih PDF maksimal 2 MB.',
    );
    final raw = await File(selected.path!).readAsBytes();
    require(
      raw.length <= maxPdf &&
          raw.length > 5 &&
          String.fromCharCodes(raw.take(5)) == '%PDF-',
      'PDF tidak valid.',
    );
    return Evidence(raw, true);
  } finally {
    await FilePicker.platform.clearTemporaryFiles();
  }
}

class Attachment extends StatefulWidget {
  const Attachment(
    this.onChanged, {
    super.key,
    this.selfie = false,
    this.optional = false,
  });
  final ValueChanged<Evidence?> onChanged;
  final bool selfie, optional;
  @override
  State<Attachment> createState() => _AttachmentState();
}

class _AttachmentState extends State<Attachment>
    with AutomaticKeepAliveClientMixin {
  Evidence? file;
  bool waiting = false;
  @override
  bool get wantKeepAlive => true;
  Future<void> pick(int source) async {
    if (waiting) return;
    setState(() => waiting = true);
    try {
      final next = source == 2
          ? await choosePdf()
          : await takePicture(fromCamera: source == 0, selfie: widget.selfie);
      if (mounted && next != null) {
        file = next;
        widget.onChanged(next);
      }
    } catch (e) {
      if (mounted) {
        toast(
          context,
          e is Problem
              ? e.message
              : 'Tidak dapat membuka media. Periksa izin atau coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.selfie
                ? 'Selfie presensi'
                : widget.optional
                ? 'Lampiran (opsional)'
                : 'Bukti izin sakit',
            style: tileTitle,
          ),
          const SizedBox(height: 5),
          Text(
            widget.selfie
                ? 'Pastikan wajah terlihat jelas.'
                : 'Foto dikompresi otomatis. Batas PDF 2 MB.',
            style: subtle,
          ),
          if (waiting) ...[gap, const LinearProgressIndicator()],
          if (file != null) ...[
            gap,
            InkWell(
              onTap: () => showEvidence(context, Future.value(file!)),
              child: Row(
                children: [
                  if (file!.pdf)
                    const Mark(Icons.picture_as_pdf_outlined, color: rose)
                  else
                    ClipRRect(
                      borderRadius: radius(10),
                      child: Image.memory(
                        file!.bytes,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        cacheWidth: 160,
                      ),
                    ),
                  hgap,
                  Expanded(
                    child: Text(
                      'Lihat ${file!.pdf ? 'PDF' : 'foto'} · ${(file!.bytes.length / 1024).ceil()} KB',
                      style: tileTitle,
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() => file = null);
                      widget.onChanged(null);
                    },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          ],
          gap,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => pick(0),
                icon: const Icon(Icons.photo_camera_outlined, size: 19),
                label: Text(widget.selfie ? 'Ambil selfie' : 'Kamera'),
              ),
              if (!widget.selfie) ...[
                OutlinedButton(
                  onPressed: () => pick(1),
                  child: const Text('Galeri'),
                ),
                OutlinedButton(
                  onPressed: () => pick(2),
                  child: const Text('PDF'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class EvidenceLink extends ConsumerWidget {
  const EvidenceLink(this.id, {super.key, this.text = 'Lihat bukti'});
  final String id, text;
  @override
  Widget build(BuildContext context, WidgetRef ref) => id.isEmpty
      ? const SizedBox.shrink()
      : TextButton.icon(
          onPressed: () {
            final a = ref.read(appProvider);
            showEvidence(context, a.repo.evidence(a.session!, id));
          },
          icon: const Icon(Icons.attach_file, size: 18),
          label: Text(text),
        );
}

Future<List<Uint8List>> _pages(Future<Evidence> pending) async {
  final file = await pending;
  if (!file.pdf) return [file.bytes];
  final pages = <Uint8List>[];
  await for (final page in Printing.raster(file.bytes, dpi: 96)) {
    pages.add(await page.toPng());
    if (pages.length >= 8) break;
  }
  return pages;
}

void showEvidence(BuildContext context, Future<Evidence> pending) {
  final result = _pages(pending);
  showDialog<void>(
    context: context,
    builder: (d) => Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(title: const Text('Pratinjau lampiran')),
        body: FutureBuilder<List<Uint8List>>(
          future: result,
          builder: (c, s) {
            if (s.hasError || s.data?.isEmpty == true) {
              return const Center(
                child: Text('Bukti tidak dapat ditampilkan.'),
              );
            }
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return PageView.builder(
              itemCount: s.data!.length,
              itemBuilder: (_, i) => Column(
                children: [
                  Expanded(
                    child: InteractiveViewer(
                      maxScale: 6,
                      child: Center(
                        child: Image.memory(s.data![i], gaplessPlayback: true),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Text(
                      '${i + 1} / ${s.data!.length}${s.data!.length == 8 ? ' · Maks. 8 halaman' : ''}',
                      style: subtle,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}
