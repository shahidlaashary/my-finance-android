import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class LocalAttachmentPreviewGrid extends StatelessWidget {
  const LocalAttachmentPreviewGrid({
    super.key,
    this.images = const [],
    this.pdfs = const [],
    this.onRemoveImage,
    this.onRemovePdf,
    this.files,
    this.onRemoveFile,
  });

  final List<XFile> images;
  final List<PlatformFile> pdfs;
  final ValueChanged<int>? onRemoveImage;
  final ValueChanged<int>? onRemovePdf;
  final List<Map<String, String>>? files;
  final ValueChanged<int>? onRemoveFile;

  @override
  Widget build(BuildContext context) {
    final stagedFiles = files;
    final total = stagedFiles?.length ?? (images.length + pdfs.length);
    if (total == 0) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.attach_file_rounded, color: colorScheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Attachments', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                Text('$total', style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: total,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1,
              ),
              itemBuilder: (context, index) {
                final isGenericFiles = stagedFiles != null;
                final genericFile = isGenericFiles ? stagedFiles[index] : null;
                final genericPath = genericFile?['path'];
                final genericName = genericFile?['name'] ?? '';
                final genericExtension = genericName.split('.').last.toLowerCase();
                final isImage = isGenericFiles
                    ? const {'jpg', 'jpeg', 'png', 'webp', 'heic', 'gif'}.contains(genericExtension)
                    : index < images.length;
                final imageIndex = index;
                final pdfIndex = index - images.length;
                final name = isGenericFiles ? genericName : (isImage ? images[imageIndex].name : pdfs[pdfIndex].name);
                return ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: colorScheme.surfaceContainerHighest,
                        child: isImage
                            ? Image.file(
                                File(isGenericFiles ? genericPath! : images[imageIndex].path),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, color: colorScheme.onSurfaceVariant),
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(genericExtension == 'pdf' || (!isGenericFiles && !isImage) ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined, size: 34, color: colorScheme.primary),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6),
                                    child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)),
                                  ),
                                ],
                              ),
                      ),
                      if (isGenericFiles ? onRemoveFile != null : (isImage ? onRemoveImage != null : onRemovePdf != null))
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Material(
                            color: Colors.black54,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () {
                                if (isGenericFiles) {
                                  onRemoveFile?.call(index);
                                } else if (isImage) {
                                  onRemoveImage?.call(imageIndex);
                                } else {
                                  onRemovePdf?.call(pdfIndex);
                                }
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
