
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:my_finance/shared/widgets/pdf_attachment_viewer_screen.dart';

import 'package:my_finance/core/models/attachment_model.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/localization/app_text.dart';

/// Kisi finance record ke attachments add, open aur remove karne wala shared widget.
class AttachmentSection extends StatefulWidget {
  final String ownerType;
  final int ownerId;
  final bool allowAdd;
  final bool showManagementMenu;
  final bool compact;
  final bool thumbnailGrid;
  final bool thumbnailCard;

  const AttachmentSection({
    super.key,
    required this.ownerType,
    required this.ownerId,
    this.allowAdd = true,
    this.showManagementMenu = true,
    this.compact = false,
    this.thumbnailGrid = false,
    this.thumbnailCard = false,
  });

  @override
  State<AttachmentSection> createState() => _AttachmentSectionState();
}

class _AttachmentSectionState extends State<AttachmentSection> {
  final ImagePicker _imagePicker = ImagePicker();

  String _tr(String value) => appText(context, value, value);

  List<AttachmentModel> _attachments = [];
  bool _loading = false;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadAttachments();
  }

  void _onAppDataChanged() {
    if (mounted) _loadAttachments();
  }

  @override
  void didUpdateWidget(covariant AttachmentSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ownerType != widget.ownerType || oldWidget.ownerId != widget.ownerId) {
      _loadAttachments();
    }
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> _loadAttachments() async {
    try {
      final items = await AttachmentService.getAttachments(
        ownerType: widget.ownerType,
        ownerId: widget.ownerId,
      );

      if (!mounted) return;

      setState(() {
        _attachments = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('${_tr('Attachments could not be loaded:')} $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _addFile(String path, String fileName) async {
    try {
      await AttachmentService.addAttachment(
        ownerType: widget.ownerType,
        ownerId: widget.ownerId,
        sourcePath: path,
        originalFileName: fileName,
      );

      await _loadAttachments();
      _showMessage(_tr('Attachment added successfully.'));
    } catch (error) {
      _showMessage('${_tr('Could not add attachment:')} $error');
    }
  }

  Future<void> _takePhoto() async {
    try {
      final XFile? photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );

      if (photo == null) return;

      await _addFile(photo.path, photo.name);
    } catch (error) {
      _showMessage('${_tr('Camera error:')} $error');
    }
  }

  Future<void> _pickPhotos() async {
    try {
      final photos = await _imagePicker.pickMultiImage(
        imageQuality: 85,
      );

      for (final photo in photos) {
        await _addFile(photo.path, photo.name);
      }
    } catch (error) {
      _showMessage('${_tr('Gallery error:')} $error');
    }
  }

  Future<void> _pickPdfs() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: true,
      );

      if (result == null) return;

      for (final file in result.files) {
        final path = file.path;

        if (path != null) {
          await _addFile(path, file.name);
        }
      }
    } catch (error) {
      _showMessage('${_tr('Could not select PDF:')} $error');
    }
  }

  Future<void> _replaceAttachment(
    AttachmentModel oldAttachment,
  ) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'jpg',
          'jpeg',
          'png',
          'webp',
          'heic',
          'pdf',
        ],
        allowMultiple: false,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final path = file.path;

      if (path == null) {
        _showMessage(_tr('Selected file path was not found.'));
        return;
      }

      // Sab se pehle nayi file save hogi.
      await AttachmentService.addAttachment(
        ownerType: widget.ownerType,
        ownerId: widget.ownerId,
        sourcePath: path,
        originalFileName: file.name,
      );

      // Nayi file save ho jane ke baad purani file delete hogi.
      if (oldAttachment.id != null) {
        await AttachmentService.deleteAttachment(
          oldAttachment.id!,
        );
      }

      await _loadAttachments();
      _showMessage(_tr('Attachment replaced successfully.'));
    } catch (error) {
      _showMessage('${_tr('Replacement error:')} $error');
    }
  }

  Future<void> _deleteAttachment(
    AttachmentModel attachment,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('Delete Attachment')),
        content: Text(
          _tr('Do you want to delete this attachment?'),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, false),
            child: Text(_tr('Cancel')),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, true),
            child: Text(_tr('Delete')),
          ),
        ],
      ),
    );

    if (confirm != true || attachment.id == null) return;

    try {
      await AttachmentService.deleteAttachment(
        attachment.id!,
      );

      await _loadAttachments();
      _showMessage(_tr('Attachment deleted successfully.'));
    } catch (error) {
      _showMessage('${_tr('Delete error:')} $error');
    }
  }

  Future<void> _openAttachment(
    AttachmentModel attachment,
  ) async {
    try {
      final file = File(attachment.filePath);

      if (!await file.exists()) {
        _showMessage(_tr('Attachment file was not found on this device.'));
        return;
      }

      if (attachment.fileType == 'image') {
        _showImagePreview(attachment);
        return;
      }

      if (attachment.fileType == 'pdf') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PdfAttachmentViewerScreen.fromFile(
              filePath: attachment.filePath,
              documentTitle: attachment.fileName,
            ),
          ),
        );
        return;
      }

      final result = await OpenFilex.open(
        attachment.filePath,
      );

      if (!result.type.toString().toLowerCase().contains('done')) {
        _showMessage(
          result.message.isNotEmpty
              ? result.message
              : _tr('Could not open file.'),
        );
      }
    } catch (error) {
      _showMessage('${_tr('File open error:')} $error');
    }
  }

  void _showImagePreview(AttachmentModel attachment) {
    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(dialogContext).size.width * 0.9,
            maxHeight: MediaQuery.of(dialogContext).size.height * 0.68,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        attachment.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: MediaQuery.of(dialogContext).size.width * 0.84,
                height: MediaQuery.of(dialogContext).size.height * 0.5,
                child: InteractiveViewer(
                  child: Image.file(
                    File(attachment.filePath),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_tr('Image preview is unavailable.')),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _buildAddButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: _processing ? null : onPressed,
      icon: Icon(icon),
      label: Text(label),
    );
  }

  Widget _buildCompactAttachments(BuildContext context) {
    if (_loading || _attachments.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: _attachments.map((attachment) {
          final isImage = attachment.fileType == 'image';
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openAttachment(attachment),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 190),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(isImage ? Icons.image_outlined : Icons.picture_as_pdf_outlined,
                  size: 16, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 6),
                Flexible(child: Text(attachment.fileName, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600))),
                const SizedBox(width: 4),
                Icon(Icons.open_in_new_rounded, size: 12, color: Theme.of(context).hintColor),
              ]),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildThumbnailGrid(BuildContext context) {
    if (_loading || _attachments.isEmpty) return const SizedBox.shrink();
    final grid = GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _attachments.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1,
      ),
      itemBuilder: (context, index) {
        final attachment = _attachments[index];
        final isImage = attachment.fileType == 'image';
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _openAttachment(attachment),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: isImage
                  ? Image.file(
                      File(attachment.filePath),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(
                        child: Icon(Icons.broken_image_outlined,
                            color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    )
                  : Center(
                      child: Icon(
                        attachment.fileType == 'pdf'
                            ? Icons.picture_as_pdf_outlined
                            : Icons.insert_drive_file_outlined,
                        size: 30,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
            ),
          ),
        );
      },
    );

    if (!widget.thumbnailCard) return grid;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.attach_file, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  _tr('Attachments'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  _attachments.length.toString(),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                ),
              ],
            ),
            const SizedBox(height: 12),
            grid,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Read-only attachment sections on detail pages show thumbnails only.
    // The grid itself stays fixed at three columns and hides when there are no files.
    if (widget.thumbnailGrid || !widget.allowAdd) return _buildThumbnailGrid(context);
    if (widget.compact) return _buildCompactAttachments(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.attach_file),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('Attachments'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text('${_attachments.length}'),
              ],
            ),
            const SizedBox(height: 12),

            if (widget.allowAdd) Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS)
                  _buildAddButton(
                    icon: Icons.camera_alt,
                    label: _tr('Camera'),
                    onPressed: _takePhoto,
                  ),
                _buildAddButton(
                  icon: Icons.photo_library,
                  label: _tr('Gallery'),
                  onPressed: _pickPhotos,
                ),
                _buildAddButton(
                  icon: Icons.picture_as_pdf,
                  label: _tr('Add PDFs'),
                  onPressed: _pickPdfs,
                ),
              ],
            ),

            const Divider(height: 24),

            if (_loading)
              const Center(
                child: CircularProgressIndicator(),
              )
            else if (_attachments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Text(_tr('No attachments added yet.')),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _attachments.length,
                itemBuilder: (context, index) {
                  final attachment = _attachments[index];
                  final isImage =
                      attachment.fileType == 'image';

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: isImage
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: Image.file(
                              File(attachment.filePath),
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(Icons.broken_image_outlined),
                              ),
                            ),
                          )
                        : Icon(
                            isImage
                                ? Icons.image
                                : attachment.fileType == 'pdf'
                                    ? Icons.picture_as_pdf
                                    : Icons.insert_drive_file,
                            color: isImage
                                ? Theme.of(context).colorScheme.primary
                                : attachment.fileType == 'pdf'
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                          ),
                    title: Text(
                      attachment.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${attachment.fileType.toUpperCase()} • '
                      '${_formatSize(attachment.fileSize)}',
                    ),
                    onTap: () => _openAttachment(attachment),
                    trailing: widget.showManagementMenu
                        ? PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'replace') {
                          _replaceAttachment(attachment);
                        } else if (value == 'delete') {
                          _deleteAttachment(attachment);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'replace',
                          child: Text(_tr('Replace')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(_tr('Delete')),
                        ),
                      ],
                    )
                        : null,
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
