import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  final mark = img.decodePng(File('tool/master.png').readAsBytesSync())!;
  for (final adaptive in [false, true]) {
    final canvas = img.Image(width: 1024, height: 1024, numChannels: 4);
    final size = adaptive ? 760 : 1024;
    final pad = (1024 - size) ~/ 2;
    if (!adaptive) img.fill(canvas, color: img.ColorRgba8(255, 255, 255, 255));
    img.compositeImage(
      canvas,
      img.copyResize(
        mark,
        width: size,
        height: size,
        interpolation: img.Interpolation.average,
      ),
      dstX: pad,
      dstY: pad,
    );
    final name = adaptive ? 'logo_foreground' : 'logo';
    File('assets/images/$name.png').writeAsBytesSync(img.encodePng(canvas));
  }
}
