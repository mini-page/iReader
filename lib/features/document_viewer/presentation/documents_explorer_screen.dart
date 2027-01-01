import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/core/document_engine/document_engine.dart';
import 'package:red_reader/core/services/app_config_service.dart';
import 'package:red_reader/core/services/document_scanner_service.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/widgets/skeleton_loaders.dart';
import 'package:red_reader/shared/widgets/unified_search_bar.dart';

enum DocumentSort { date, title, size, type }

class _ExplorerEntry {
  final String? filePath;
  final String? contentUri;
  final String name;
  final String extension;
  final int sizeBytes;
  final DateTime lastModified;

  const _ExplorerEntry({
    this.filePath,
    this.contentUri,
    required this.name,
    required this.extension,
    required this.sizeBytes,
    required this.lastModified,
  });

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get cleanTitle {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  String get displaySubtitlePath => filePath ?? 'Linked folder';
}

class DocumentsExplorerScreen extends ConsumerStatefulWidget {
  const DocumentsExplorerScreen({super.key});

  @override
  ConsumerState<DocumentsExplorerScreen> createState() =>
      _DocumentsExplorerScreenState();
}

class _DocumentsExplorerScreenState
    extends ConsumerState<DocumentsExplorerScreen> {
  bool _isLoading = true;
  bool _isOpeningSaf = false;
  bool _allowFullScan = false;
  bool _hasPermission = true;
  List<String> _linkedFolders = const [];
  List<_ExplorerEntry> _allDocuments = const [];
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

    final config = await AppConfigService.getBuildConfig();
    _allowFullScan = config.allowFullScan;

    if (config.allowFullScan) {
      final hasPerm = await DocumentScannerService.hasStoragePermission();
      if (!hasPerm) {
        final granted = await DocumentScannerService.requestStoragePermission();
        if (!mounted) return;
        _hasPermission = granted;
      } else {
        _hasPermission = true;
      }

      final docs = await DocumentScannerService.scanDeviceDocuments();
      if (!mounted) return;
      setState(() {
        _allDocuments = docs
            .map((d) => _ExplorerEntry(
                  filePath: d.path,
                  name: d.name,
                  extension: d.extension,
                  sizeBytes: d.sizeBytes,
                  lastModified: d.lastModified,
                ))
            .toList(growable: false);
        _isLoading = false;
      });
      return;
    }

    // Play Store build: zero-permission SAF linked folders only.
    final folders = await AppConfigService.getLinkedFolders();
    final safDocs = await AppConfigService.scanLinkedFolders();
    if (!mounted) return;
    setState(() {
      _hasPermission = true;
      _linkedFolders = folders;
      _allDocuments = safDocs
          .map((d) => _ExplorerEntry(
                contentUri: d.uri,
                name: d.name,
                extension: d.extension,
                sizeBytes: d.sizeBytes,
                lastModified: d.lastModified,
              ))
          .toList(growable: false);
      _isLoading = false;
    });
  }

  Future<void> _linkSafFolder() async {
    final uri = await AppConfigService.pickSafFolder();
    if (uri != null && mounted) {
      await _loadDocuments();
    }
  }

  Future<void> _removeSafFolder(String uri) async {
    await AppConfigService.removeLinkedFolder(uri);
    if (mounted) {
      await _loadDocuments();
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
        allowedExtensions: DocumentEngine.supportedExtensions.toList()..sort(),
      );

      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final path = picked.path;
      final name = picked.name;

      if (path == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not access that file path. Please choose a local file.',
              ),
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

  Future<void> _openEntry(_ExplorerEntry doc) async {
    if (doc.filePath != null) {
      context.push('/document-viewer', extra: {
        'filePath': doc.filePath!,
        'fileName': doc.name,
      });
      return;
    }

    if (doc.contentUri != null) {
      setState(() => _isOpeningSaf = true);
      final copied = await AppConfigService.copyContentUriToCache(
        doc.contentUri!,
        fileName: doc.name,
      );
      if (!mounted) return;
      setState(() => _isOpeningSaf = false);

      if (copied == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not read file from linked folder.'),
          ),
        );
        return;
      }

      context.push('/document-viewer', extra: {
        'filePath': copied['filePath'],
        'fileName': copied['fileName'],
      });
    }
  }

  List<_ExplorerEntry> get _filteredDocuments {
    final list = _allDocuments.where((doc) {
      final matchesQuery = _searchQuery.isEmpty ||
          doc.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          doc.displaySubtitlePath
              .toLowerCase()
              .contains(_searchQuery.toLowerCase());

      final extUpper = doc.extension.toUpperCase();
      final matchesFilter = _selectedFilter == 'ALL' ||
          extUpper == _selectedFilter ||
          (_selectedFilter == 'MD' && extUpper == 'MARKDOWN') ||
          (_selectedFilter == 'HTML' && extUpper == 'HTM');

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
    return _allDocuments.where((d) {
      final extUpper = d.extension.toUpperCase();
      return extUpper == filter ||
          (filter == 'MD' && extUpper == 'MARKDOWN') ||
          (filter == 'HTML' && extUpper == 'HTM');
    }).length;
  }

  Color _colorForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return const Color(0xFFFF3B3B);
      case 'docx':
      case 'odt':
        return const Color(0xFF007AFF);
      case 'pptx':
        return const Color(0xFFFF6B2C);
      case 'txt':
      case 'srt':
        return const Color(0xFF34C759);
      case 'epub':
      case 'fb2':
        return const Color(0xFFAF52DE);
      case 'md':
      case 'markdown':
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

  String _friendlyFolderLabel(String treeUri) {
    final decoded = Uri.decodeFull(treeUri);
    final idx = decoded.lastIndexOf(':');
    if (idx >= 0 && idx < decoded.length - 1) {
      return decoded.substring(idx + 1);
    }
    return decoded.split('/').last;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

    const filterOptions = [
      'ALL',
      'PDF',
      'EPUB',
      'DOCX',
      'ODT',
      'PPTX',
      'FB2',
      'TXT',
      'MD',
      'SRT',
      'RTF',
      'HTML',
    ];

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
          if (!_allowFullScan)
            IconButton(
              tooltip: 'Link folder',
              icon: Icon(LucideIcons.folderPlus,
                  color: onSurface.withValues(alpha: 0.85), size: 20),
              onPressed: _linkSafFolder,
            ),
          IconButton(
            tooltip: 'Rescan',
            icon: Icon(Icons.refresh_rounded,
                color: onSurface.withValues(alpha: 0.85)),
            onPressed: _loadDocuments,
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Search (with integrated Sort) & Pick Single File Bar
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: UnifiedSearchBar(
                  hintText: 'Search documents...',
                  query: _searchQuery,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  onSortTapDown: _showSortPopup,
                  sortTooltip: 'Sort documents',
                  trailingAction: Tooltip(
                    message: 'Pick single file',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: _pickWithSystemPicker,
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : Colors.black.withValues(alpha: 0.04),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          LucideIcons.folderOpen,
                          color: Color(settings.orpColorValue),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Linked folders chips (Play Store SAF mode)
              if (!_allowFullScan && _linkedFolders.isNotEmpty)
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: _linkedFolders.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final uri = _linkedFolders[i];
                      return InputChip(
                        label: Text(
                          _friendlyFolderLabel(uri),
                          style: const TextStyle(fontSize: 11),
                        ),
                        avatar: const Icon(LucideIcons.folder, size: 14),
                        onDeleted: () => _removeSafFolder(uri),
                        visualDensity: VisualDensity.compact,
                      );
                    },
                  ),
                ),

              // Filter Chips
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  itemCount: filterOptions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final filter = filterOptions[i];
                    final count = _countForFilter(filter);
                    final isSelected = _selectedFilter == filter;

                    return GestureDetector(
                      onTap: () => setState(() => _selectedFilter = filter),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFFF3B3B)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.black.withValues(alpha: 0.04)),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              filter,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : onSurface.withValues(alpha: 0.7),
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                            if (count > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.white.withValues(alpha: 0.25)
                                      : onSurface.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : onSurface.withValues(alpha: 0.5),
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

              // Permission banner (GitHub build only)
              if (_allowFullScan && !_hasPermission)
                Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF9500).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFFF9500).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        color: Color(0xFFFF9500),
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Full Storage Access Needed',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              'Allow permission to scan documents across device folders.',
                              style: TextStyle(
                                color: onSurface.withValues(alpha: 0.6),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFF9500),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _requestPermission,
                        child: const Text(
                          'Grant',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 8),

              // Document List
              Expanded(
                child: _isLoading
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: SkeletonList(count: 5, isDark: isDark),
                      )
                    : _filteredDocuments.isEmpty
                        ? _buildEmptyState(onSurface)
                        : RefreshIndicator(
                            onRefresh: _loadDocuments,
                            color: const Color(0xFFFF3B3B),
                            child: ListView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 8, 20, 100),
                              itemCount: _filteredDocuments.length,
                              itemBuilder: (ctx, i) {
                                final doc = _filteredDocuments[i];
                                final color = _colorForExtension(doc.extension);

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: cardColor,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: onSurface.withValues(alpha: 0.05),
                                    ),
                                    boxShadow: isDark
                                        ? []
                                        : [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: 0.02),
                                              blurRadius: 10,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    leading: doc.extension.toLowerCase() ==
                                                'epub' &&
                                            doc.filePath != null
                                        ? _EpubCoverLeading(
                                            filePath: doc.filePath!,
                                            fallbackColor: color,
                                          )
                                        : Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color:
                                                  color.withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              doc.extension.toUpperCase(),
                                              style: TextStyle(
                                                color: color,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 10,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: 4),
                                        Text(
                                          '${doc.formattedSize} • ${_formatDate(doc.lastModified)}',
                                          style: TextStyle(
                                            color: onSurface.withValues(
                                              alpha: 0.45,
                                            ),
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          doc.displaySubtitlePath,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: onSurface.withValues(
                                              alpha: 0.25,
                                            ),
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ),
                                    trailing: Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: onSurface.withValues(alpha: 0.3),
                                    ),
                                    onTap: () => _openEntry(doc),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
          if (_isOpeningSaf)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF3B3B)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(Color onSurface) {
    final needsFolder = !_allowFullScan && _linkedFolders.isEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              needsFolder ? LucideIcons.folderPlus : LucideIcons.fileSearch,
              size: 64,
              color: onSurface.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 16),
            Text(
              needsFolder
                  ? 'Link a Reading Folder'
                  : (_searchQuery.isEmpty
                      ? 'No $_selectedFilter documents found'
                      : 'No matching documents'),
              style: TextStyle(
                color: onSurface.withValues(alpha: 0.7),
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              needsFolder
                  ? 'Select your Books or Download folder once with zero broad storage permissions.'
                  : 'Tap below to choose any document via the system file picker.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: onSurface.withValues(alpha: 0.45),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 20),
            if (needsFolder) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFF3B3B),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(LucideIcons.folderPlus, size: 18),
                label: const Text('Link Folder'),
                onPressed: _linkSafFolder,
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(LucideIcons.folderOpen, size: 18),
              label: const Text('Pick Single File'),
              onPressed: _pickWithSystemPicker,
            ),
          ],
        ),
      ),
    );
  }

  void _showSortPopup(Offset offset) {
    final accent = Color(ref.read(settingsProvider).orpColorValue);
    showUnifiedSortPopup<DocumentSort>(
      context,
      anchorGlobalPosition: offset,
      selected: _currentSort,
      ascending: _sortAscending,
      accent: accent,
      options: const [
        UnifiedSortOption(value: DocumentSort.date, label: 'Date Modified'),
        UnifiedSortOption(value: DocumentSort.title, label: 'Document Title'),
        UnifiedSortOption(value: DocumentSort.size, label: 'File Size'),
        UnifiedSortOption(value: DocumentSort.type, label: 'File Type'),
      ],
      onSelected: (type) {
        setState(() {
          if (_currentSort == type) {
            _sortAscending = !_sortAscending;
          } else {
            _currentSort = type;
            _sortAscending = false;
          }
        });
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
      () => DocumentEngine.getEpubCoverPath(widget.filePath),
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
              errorBuilder: (_, _, _) => _fallback(),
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
