import 'diary_store_web.dart';

import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

Future<XFile?> pickCamera(BuildContext context, ImagePicker picker) async {
  late final web.MediaStream stream;
  try {
    stream = await web.window.navigator.mediaDevices
        .getUserMedia(
          web.MediaStreamConstraints(video: true.toJS, audio: false.toJS),
        )
        .toDart;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Камера недоступна. Проверьте разрешение Chrome или выберите фото из файла.',
          ),
        ),
      );
    }
    return null;
  }
  try {
    if (!context.mounted) return null;
    web.HTMLVideoElement? preview;
    return await showDialog<XFile>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Снимок с камеры'),
        content: SizedBox(
          width: 480,
          height: 300,
          child: HtmlElementView.fromTagName(
            tagName: 'video',
            onElementCreated: (element) {
              final video = element as web.HTMLVideoElement;
              preview = video;
              video
                ..autoplay = true
                ..muted = true
                ..playsInline = true
                ..srcObject = stream;
              video.style
                ..width = '100%'
                ..height = '100%'
                ..objectFit = 'contain'
                ..pointerEvents = 'none';
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final video = preview;
              if (video == null ||
                  video.videoWidth == 0 ||
                  video.videoHeight == 0) {
                return;
              }
              final width = math.min(1080, video.videoWidth);
              final canvas = web.HTMLCanvasElement()
                ..width = width
                ..height = (width * video.videoHeight / video.videoWidth)
                    .round();
              canvas.context2D.drawImage(
                video,
                0,
                0,
                canvas.width.toDouble(),
                canvas.height.toDouble(),
              );
              final jpeg = canvas.toDataURL('image/jpeg', 0.8.toJS);
              Navigator.pop(
                context,
                XFile.fromData(
                  base64Decode(jpeg.split(',').last),
                  mimeType: 'image/jpeg',
                  name: 'camera.jpg',
                ),
              );
            },
            child: const Text('Сделать снимок'),
          ),
        ],
      ),
    );
  } finally {
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }
}

Future<DiaryPhoto> pickedPhoto(XFile file) => file.readAsBytes();
ImageProvider diaryImage(DiaryPhoto photo) => MemoryImage(photo);
