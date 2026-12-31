import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:file_picker/file_picker.dart';

import 'package:red_reader/core/services/document_scanner_service.dart';
import 'package:red_reader/core/services/epub_parser_service.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/widgets/skeleton_loaders.dart';

enum DocumentSort { date, title, size, type }

class DocumentsExplorerScreen extends ConsumerStatefulWidget {
  const DocumentsExplorerScreen({super.key});

  @override
  ConsumerState<DocumentsExplorerScreen> createState() => _DocumentsExplorerScreenState();
}

class _DocumentsExplorerScreenState extends ConsumerState<DocumentsExplorerScreen> {
  bool _isLoading = true;
  bool _hasPermission = true;
  List<ScannedDocument> _allDocuments = [];
  String _searchQuery = '';
  String _selectedFilter = 'ALL';
  DocumentSort _currentSort = DocumentSort.date;
  bool _sortAscending = false;

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  Future<void> _loadDocuments() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    final hasPerm = await DocumentScannerService.hasStoragePermission();
    if (!hasPerm) {
      final granted = await DocumentScannerService.requestStoragePermission();
      if (!mounted) return;
      setState(() => _hasPermission = granted);
    } else {
      if (!mounted) return;
      setState(() => _hasPermission = true);
    }

    final docs = await DocumentScannerService.scanDeviceDocuments();
    if (mounted) {
      setState(() {
        _allDocuments = docs;
        _isLoading = false;
      });
    }
  }

  Future<void> _requestPermission() async {
    final granted = await DocumentScannerService.requestStoragePermission();
    if (!mounted) return;
    setState(() => _hasPermission = granted);
    if (granted) {
      _loadDocuments();
    }
  }

  Future<void> _pickWithSystemPicker() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'pdf', 'epub', 'docx', 'txt', 'md', 'rtf', 'html', 'htm', 'lrc', 'csv', 'json', 'log'
        ],
      );

      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final path = picked.path;
      final name = picked.name;

      if (path == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not access that file path. Please select a local file on device storage.'),
            ),
          );
        }
        return;
      }

      if (mounted) {
        context.push('/document-viewer', extra: {
          'filePath': path,
          'fileName': name,
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error picking file: $e')),
        );
      }
    }
  }

  List<ScannedDocument> get _filteredDocuments {
    var list = _allDocuments.where((doc) {
      final matchesQuery = _searchQuery.isEmpty ||
          doc.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          doc.path.toLowerCase().contains(_searchQuery.toLowerCase());

      final matchesFilter = _selectedFilter == 'ALL' ||
          doc.extension.toUpperCase() == _selectedFilter;

      return matchesQuery && matchesFilter;
    }).toList();

    list.sort((a, b) {
      int cmp = 0;
      switch (_currentSort) {
        case DocumentSort.date:
          cmp = a.lastModified.compareTo(b.lastModified);
          break;
        case DocumentSort.title:
          cmp = a.cleanTitle.toLowerCase().compareTo(b.cleanTitle.toLowerCase());
          break;
        case DocumentSort.size:
          cmp = a.sizeBytes.compareTo(b.sizeBytes);
          break;
        case DocumentSort.type:
          cmp = a.extension.compareTo(b.extension);
          break;
      }
      return _sortAscending ? cmp : -cmp;
    });

    return list;
  }

  int _countForFilter(String filter) {
    if (filter == 'ALL') return _allDocuments.length;
    return _allDocuments.where((d) => d.extension.toUpperCase() == filter).length;
  }

  Color _colorForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return const Color(0xFFFF3B3B);
      case 'docx':
        return const Color(0xFF007AFF);
      case 'txt':
        return const Color(0xFF34C759);
      case 'epub':
        return const Color(0xFFAF52DE);
      case 'md':
        return const Color(0xFFFF9500);
      case 'rtf':
      case 'html':
      case 'htm':
        return const Color(0xFF5AC8FA);
      case 'lrc':
      case 'json':
      case 'csv':
        return const Color(0xFFFFCC00);
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

    final filterOptions = ['ALL', 'PDF', 'EPUB', 'DOCX', 'TXT', 'MD', 'RTF', 'HTML'];

    return Scaffold(
      backgroundColor: isDark
          ? (settings.showOledBlack ? Colors.black : const Color(0xFF121212))
          : const Color(0xFFF6F6F6),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left_rounded, color: onSurface, size: 30),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Open Documents',
          style: GoogleFonts.lexend(
            color: onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Rescan storage',
            icon: Icon(Icons.refresh_rounded, color: onSurface.withValues(alpha: 0.8)),
            onPressed: _loadDocuments,
          ),
          IconButton(
            tooltip: 'Browse file system',
            icon: Icon(LucideIcons.folderOpen, color: const Color(0xFFFF3B3B)),
            onPressed: _pickWithSystemPicker,
          ),
        ],
      ),
      body: Column(
        children: [
          // Search & Sort Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: TextField(
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(color: onSurface, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Search documents on device...',
                        hintStyle: TextStyle(color: onSurface.withValues(alpha: 0.35)),
                        prefixIcon: Icon(Icons.search_rounded, color: onSurface.withValues(alpha: 0.4), size: 20),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () => setState(() => _searchQuery = ''),
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTapDown: (details) => _showSortPopup(details.globalPosition),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.sort_rounded, color: onSurface.withValues(alpha: 0.7), size: 20),
                  ),
                ),
              ],
            ),
          ),

          // Filter Chips / Pills below Search Bar
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              itemCount: filterOptions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final filter = filterOptions[i];
                final count = _countForFilter(filter);
                final isSelected = _selectedFilter == filter;

                return GestureDetector(
                  onTap: () => setState(() => _selectedFilter = filter),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFFFF3B3B)
                          : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04)),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected ? const Color(0xFFFF3B3B) : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          filter,
                          style: TextStyle(
                            color: isSelected ? Colors.white : onSurface.withValues(alpha: 0.7),
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          ),
                        ),
                        if (count > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Colors.white.withValues(alpha: 0.25)
                                  : onSurface.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                color: isSelected ? Colors.white : onSurface.withValues(alpha: 0.5),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Permission Warning Banner if not granted
          if (!_hasPermission)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFF9500).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFF9500).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.shield_outlined, color: Color(0xFFFF9500), size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Full Storage Access Needed',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Text(
                          'Allow permission to scan documents across all folders.',
                          style: TextStyle(color: onSurface.withValues(alpha: 0.6), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFF9500),
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _requestPermission,
                    child: const Text('Grant', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),

          // Document List
          Expanded(
            child: _isLoading
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: SkeletonList(count: 5, isDark: isDark),
                  )
                : _filteredDocuments.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.fileSearch, size: 64, color: onSurface.withValues(alpha: 0.2)),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.isEmpty ? 'No $_selectedFilter documents found' : 'No matching documents',
                                style: TextStyle(color: onSurface.withValues(alpha: 0.6), fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tap browse to choose any file directly with the file picker.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: onSurface.withValues(alpha: 0.4), fontSize: 12),
                              ),
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFFF3B3B),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(LucideIcons.folderOpen, size: 18),
                                label: const Text('Browse Device Files'),
                                onPressed: _pickWithSystemPicker,
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadDocuments,
                        color: const Color(0xFFFF3B3B),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                          itemCount: _filteredDocuments.length,
                          itemBuilder: (ctx, i) {
                            final doc = _filteredDocuments[i];
                            final color = _colorForExtension(doc.extension);

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: cardColor,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: onSurface.withValues(alpha: 0.05)),
                                boxShadow: isDark ? [] : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.02),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                leading: doc.extension.toLowerCase() == 'epub'
                                    ? _EpubCoverLeading(
                                        filePath: doc.path,
                                        fallbackColor: color,
                                      )
                                    : Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: color.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          doc.extension.toUpperCase(),
                                          style: TextStyle(
                                            color: color,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                title: Text(
                                  doc.cleanTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: onSurface,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    Text(
                                      '${doc.formattedSize} • ${_formatDate(doc.lastModified)}',
                                      style: TextStyle(color: onSurface.withValues(alpha: 0.45), fontSize: 12),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      doc.path,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: onSurface.withValues(alpha: 0.25), fontSize: 10),
                                    ),
                                  ],
                                ),
                                trailing: Icon(Icons.arrow_forward_ios_rounded, size: 14, color: onSurface.withValues(alpha: 0.3)),
                                onTap: () {
                                  context.push('/document-viewer', extra: {
                                    'filePath': doc.path,
                                    'fileName': doc.name,
                                  });
                                },
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  void _showSortPopup(Offset offset) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Sort',
      barrierColor: Colors.transparent,
      pageBuilder: (context, anim1, anim2) {
        return Stack(
          children: [
            Positioned(
              left: (offset.dx - 180).clamp(16.0, MediaQuery.of(context).size.width - 216),
              top: offset.dy + 10,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: 200,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF2C2C2E) : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 40,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildSortTile('Date Modified', DocumentSort.date),
                      _buildSortTile('Document Title', DocumentSort.title),
                      _buildSortTile('File Size', DocumentSort.size),
                      _buildSortTile('File Type', DocumentSort.type),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSortTile(String label, DocumentSort type) {
    final isSelected = _currentSort == type;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(
        label,
        style: TextStyle(
          color: isSelected ? const Color(0xFFFF3B3B) : onSurface,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 14,
        ),
      ),
      trailing: isSelected
          ? Icon(
              _sortAscending
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              color: const Color(0xFFFF3B3B),
              size: 16,
            )
          : null,
      onTap: () {
        setState(() {
          if (_currentSort == type) {
            _sortAscending = !_sortAscending;
          } else {
            _currentSort = type;
            _sortAscending = false;
          }
        });
        Navigator.pop(context);
      },
    );
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

class _EpubCoverLeading extends StatefulWidget {
  final String filePath;
  final Color fallbackColor;

  const _EpubCoverLeading({
    required this.filePath,
    required this.fallbackColor,
  });

  @override
  State<_EpubCoverLeading> createState() => _EpubCoverLeadingState();
}

class _EpubCoverLeadingState extends State<_EpubCoverLeading> {
  static final Map<String, Future<String?>> _cache = {};
  late final Future<String?> _coverFuture;

  @override
  void initState() {
    super.initState();
    _coverFuture = _cache.putIfAbsent(
      widget.filePath,
      () => EpubParserService.getCoverThumbnailPath(widget.filePath),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _coverFuture,
      builder: (context, snapshot) {
        final coverPath = snapshot.data;
        if (coverPath != null) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(coverPath),
              width: 44,
              height: 54,
              fit: BoxFit.cover,
              cacheWidth: 132,
              errorBuilder: (_, __, ___) => _fallback(),
            ),
          );
        }
        return _fallback();
      },
    );
  }

  Widget _fallback() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: widget.fallbackColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Text(
        'EPUB',
        style: TextStyle(
          color: widget.fallbackColor,
          fontWeight: FontWeight.bold,
          fontSize: 10,
        ),
      ),
    );
  }
}
