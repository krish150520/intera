import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/media_service.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/widgets/custom_avatar.dart';
import '../../../shared/widgets/live_username.dart';
import '../../../core/services/reaction_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../shared/widgets/share_post_sheet.dart';

class EchoViewerScreen extends StatefulWidget {
  final List<Post> posts;
  final int initialIndex;

  const EchoViewerScreen({
    super.key,
    required this.posts,
    required this.initialIndex,
  });

  @override
  State<EchoViewerScreen> createState() => _EchoViewerScreenState();
}

class _EchoViewerScreenState extends State<EchoViewerScreen> {
  late PageController _pageController;
  int _currentIndex = 0;
  List<Post> _postsList = [];
  bool _isReloading = false;

  @override
  void initState() {
    super.initState();
    _postsList = List.from(widget.posts);
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _reloadPosts() async {
    if (_isReloading) return;
    setState(() => _isReloading = true);
    try {
      final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
      Query query = FirebaseFirestore.instance
          .collection('posts')
          .where('type', isEqualTo: 'video');

      if (widget.posts.isNotEmpty) {
        final first = widget.posts.first;
        // 1. Audio Page context
        final allShareAudio = widget.posts.every((p) => p.audioId == first.audioId && first.audioId != null);
        if (allShareAudio) {
          query = query.where('audioId', isEqualTo: first.audioId);
        } else {
          // 2. Profile context
          final allShareAuthor = widget.posts.every((p) => p.authorId == first.authorId);
          if (allShareAuthor) {
            query = query.where('authorId', isEqualTo: first.authorId);
          }
        }
      }

      final snap = await query.orderBy('createdAt', descending: true).limit(40).get();
      if (snap.docs.isNotEmpty) {
        final reloaded = snap.docs.map((doc) => Post.fromFirestore(doc, myUid)).toList();
        setState(() {
          _postsList = reloaded;
          if (_currentIndex >= _postsList.length) {
            _currentIndex = 0;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Feed reloaded!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error reloading EchoViewer: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to reload: $e')),
      );
    } finally {
      setState(() => _isReloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_postsList.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text(
            'No Echos found.',
            style: TextStyle(color: Colors.white, fontSize: 16),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: RefreshIndicator(
        color: Colors.white,
        backgroundColor: const Color(0xFF1E1E1E),
        onRefresh: _reloadPosts,
        child: PageView.builder(
          controller: _pageController,
          scrollDirection: Axis.vertical,
          itemCount: _postsList.length,
          physics: const AlwaysScrollableScrollPhysics(),
          onPageChanged: (index) {
            setState(() {
              _currentIndex = index;
            });
          },
          itemBuilder: (context, index) {
            final post = _postsList[index];
            final isActive = index == _currentIndex;
            return _EchoPlayerItem(
              post: post,
              isActive: isActive,
              onBack: () => Navigator.of(context).pop(),
              onReload: _reloadPosts,
              isReloading: _isReloading,
            );
          },
        ),
      ),
    );
  }
}

class _EchoPlayerItem extends StatefulWidget {
  final Post post;
  final bool isActive;
  final VoidCallback onBack;
  final VoidCallback onReload;
  final bool isReloading;

  const _EchoPlayerItem({
    required this.post,
    required this.isActive,
    required this.onBack,
    required this.onReload,
    required this.isReloading,
  });

  @override
  State<_EchoPlayerItem> createState() => _EchoPlayerItemState();
}

class _EchoPlayerItemState extends State<_EchoPlayerItem>
    with SingleTickerProviderStateMixin {
  VideoPlayerController? _controller;
  VideoPlayerController? _audioController;
  bool _isInitialized = false;
  bool _isPlaying = false;
  String? _currentCoverUrl;

  bool _showHeartAnimation = false;

  // Single tap play/pause overlay animation
  bool _showPlayOverlay = false;
  IconData _overlayIcon = Icons.play_arrow_rounded;

  // Real-time reactions
  int _likeCount = 0;
  bool _isLiked = false;

  late final AnimationController _heartAnimController;
  late final Animation<double> _heartScale;

  @override
  void initState() {
    super.initState();
    _likeCount = widget.post.likeCount;
    _currentCoverUrl = widget.post.videoThumbnailUrl;
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _isLiked = widget.post.isLiked || widget.post.reactions.containsKey(myUid);

    _heartAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _heartScale = CurvedAnimation(
      parent: _heartAnimController,
      curve: Curves.elasticOut,
    );

    if (widget.isActive) {
      _initVideo();
    }
  }

  @override
  void didUpdateWidget(covariant _EchoPlayerItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _initVideo();
    } else if (!widget.isActive && oldWidget.isActive) {
      _pauseVideo();
    }
  }

  Future<void> _initVideo() async {
    if (_controller != null) {
      _controller!.play();
      _audioController?.play();
      setState(() {
        _isPlaying = true;
      });
      return;
    }

    if (widget.post.imageUrl == null || widget.post.imageUrl!.isEmpty) return;

    try {
      _controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.post.imageUrl!),
      );

      final hasCustomAudio = widget.post.audioUrl != null &&
          widget.post.audioUrl!.isNotEmpty &&
          widget.post.audioUrl != widget.post.imageUrl;

      if (hasCustomAudio) {
        _audioController = VideoPlayerController.networkUrl(
          Uri.parse(widget.post.audioUrl!),
        );
      }

      await _controller!.initialize();

      if (hasCustomAudio) {
        _controller!.setVolume(0.0);
        await _audioController!.initialize();
        _audioController!.setLooping(true);
      }

      if (!mounted) return;
      setState(() {
        _isInitialized = true;
        _isPlaying = true;
      });
      _controller!.setLooping(true);
      _controller!.play();
      _audioController?.play();
    } catch (e) {
      debugPrint('[EchoPlayer] Error initializing video/audio: $e');
    }
  }

  void _pauseVideo() {
    _controller?.pause();
    _audioController?.pause();
    if (mounted) {
      setState(() {
        _isPlaying = false;
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _audioController?.dispose();
    _heartAnimController.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    if (!_isInitialized || _controller == null) return;
    HapticFeedback.lightImpact();
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _audioController?.pause();
      setState(() {
        _isPlaying = false;
        _overlayIcon = Icons.pause_rounded;
        _showPlayOverlay = true;
      });
    } else {
      _controller!.play();
      _audioController?.play();
      setState(() {
        _isPlaying = true;
        _overlayIcon = Icons.play_arrow_rounded;
        _showPlayOverlay = true;
      });
    }
    debugPrint('[EchoPlayer] Play state toggled. Playing: $_isPlaying');

    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) {
        setState(() {
          _showPlayOverlay = false;
        });
      }
    });
  }

  void _handleDoubleTap() async {
    if (_showHeartAnimation) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _showHeartAnimation = true;
    });
    _heartAnimController.forward(from: 0.0);

    // If not liked already, toggle like
    if (!_isLiked) {
      _toggleLike();
    }

    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() {
          _showHeartAnimation = false;
        });
      }
    });
  }

  void _toggleLike() async {
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (myUid.isEmpty) return;

    HapticFeedback.selectionClick();
    setState(() {
      if (_isLiked) {
        _isLiked = false;
        _likeCount--;
      } else {
        _isLiked = true;
        _likeCount++;
      }
    });

    try {
      await ReactionService.toggleReaction(
        postId: widget.post.id,
        postAuthorId: widget.post.authorId,
        postTitle: widget.post.title,
        currentUid: myUid,
        reactionType: 'like',
      );
    } catch (e) {
      // Revert if error
      if (mounted) {
        setState(() {
          if (_isLiked) {
            _isLiked = false;
            _likeCount--;
          } else {
            _isLiked = true;
            _likeCount++;
          }
        });
      }
    }
  }

  void _openCommentsSheet() {
    final c = context.appColors;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _EchoCommentsSheet(
        postId: widget.post.id,
        postAuthorId: widget.post.authorId,
        postRealAuthorId: widget.post.realAuthorId,
      ),
    );
  }

  void _sharePost() {
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (myUid.isEmpty) return;
    SharePostSheet.show(context, widget.post, myUid);
  }

  bool get _isPostAuthor {
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return widget.post.authorId == myUid && myUid.isNotEmpty;
  }

  void _showCoverMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final c = context.appColors;
        return Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Manage Echo Cover',
                    style: TextStyle(
                      color: c.textHi,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.photo_library_rounded, color: c.primary),
                  title: Text('Change Cover Thumbnail', style: TextStyle(color: c.textHi)),
                  onTap: () {
                    Navigator.of(context).pop();
                    _pickAndUploadCover();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                  title: const Text('Remove Custom Cover', style: TextStyle(color: Colors.red)),
                  onTap: () {
                    Navigator.of(context).pop();
                    _removeCover();
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickAndUploadCover() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Uploading cover...'), duration: Duration(seconds: 1)),
    );

    try {
      final oldCoverUrl = _currentCoverUrl;
      final ts = DateTime.now().millisecondsSinceEpoch;
      final result = await MediaService.instance.uploadImage(
        File(file.path),
        folder: 'posts/thumbnails',
        publicId: 'edit_${widget.post.id}_$ts',
      );
      final url = result.secureUrl;

      await FirebaseFirestore.instance
          .collection('posts')
          .doc(widget.post.id)
          .update({'videoThumbnailUrl': url});

      if (oldCoverUrl != null &&
          oldCoverUrl.isNotEmpty &&
          oldCoverUrl != url &&
          !oldCoverUrl.contains('firebase')) {
        try {
          await MediaService.instance.deleteMedia(url: oldCoverUrl);
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _currentCoverUrl = url;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('🎉 Cover updated successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update cover: $e')),
        );
      }
    }
  }

  Future<void> _removeCover() async {
    try {
      final oldCoverUrl = _currentCoverUrl;
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(widget.post.id)
          .update({'videoThumbnailUrl': FieldValue.delete()});

      if (oldCoverUrl != null &&
          oldCoverUrl.isNotEmpty &&
          !oldCoverUrl.contains('firebase')) {
        try {
          await MediaService.instance.deleteMedia(url: oldCoverUrl);
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _currentCoverUrl = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('🗑️ Custom cover removed!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove cover: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {


    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Video Layer ──────────────────────────────────────────────────────
        GestureDetector(
          onTap: _togglePlayPause,
          onDoubleTap: _handleDoubleTap,
          behavior: HitTestBehavior.opaque,
          child: Center(
            child: _isInitialized && _controller != null
                ? SizedBox.expand(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: _controller!.value.size.width,
                        height: _controller!.value.size.height,
                        child: VideoPlayer(_controller!),
                      ),
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_currentCoverUrl != null &&
                          _currentCoverUrl!.isNotEmpty)
                        Image.network(
                          _currentCoverUrl!,
                          fit: BoxFit.cover,
                        )
                      else
                        Container(color: Colors.black),
                      BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.3),
                        ),
                      ),
                      const Center(
                        child: _PulseLoader(),
                      ),
                    ],
                  ),
          ),
        ),

        // ── Vignette Gradients ───────────────────────────────────────────────
        // Top shadow
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 100,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.55),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        // Bottom shadow
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 220,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.7),
                ],
              ),
            ),
          ),
        ),

        // ── Navigation Header (Top Left) ─────────────────────────────────────
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 12,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                onPressed: widget.onBack,
              ),
              const Text(
                'Echos',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),

        // ── Reload Button (Top Right, Left of Create) ────────────────────────
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          right: 68,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                child: IconButton(
                  icon: widget.isReloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                  onPressed: widget.onReload,
                ),
              ),
            ),
          ),
        ),

        // ── Create Echo Button (Top Right) ────────────────────────────────────
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          right: 16,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                child: IconButton(
                  icon: const Icon(
                    Icons.video_call_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                  onPressed: () {
                    Navigator.of(context).pushNamed('/create-echo');
                  },
                ),
              ),
            ),
          ),
        ),

        // ── Overlay Controls (Bottom Left Information) ───────────────────────
        Positioned(
          left: 14,
          bottom: 24,
          right: 80,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // User info row
              Row(
                children: [
                  CustomAvatar(
                    name: widget.post.authorName,
                    imageUrl: widget.post.authorAvatarUrl,
                    userId: widget.post.authorId,
                    radius: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.post.authorName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        LiveUsername(
                          userId: widget.post.authorId,
                          fallback: widget.post.authorUsername,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Caption details
              if (widget.post.title.isNotEmpty)
                Text(
                  widget.post.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (widget.post.body.isNotEmpty && widget.post.body.trim() != widget.post.title.trim()) ...[
                const SizedBox(height: 4),
                Text(
                  widget.post.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              // Audio Pill
              GestureDetector(
                onTap: () {
                  if (widget.post.audioId != null) {
                    Navigator.of(context).pushNamed(
                      '/audio-page',
                      arguments: {
                        'audioId': widget.post.audioId!,
                        'audioTitle': widget.post.audioTitle ?? 'Original audio',
                        'audioAuthorId': widget.post.audioAuthorId,
                      },
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.music_note_rounded, color: Colors.white, size: 14),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.post.audioTitle ?? 'Original audio · ${widget.post.authorUsername}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── Action Buttons Sidebar (Right Side) ──────────────────────────────
        Positioned(
          right: 14,
          bottom: 30,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Karma / Like button
              _SidebarAction(
                icon: _isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                iconColor: _isLiked ? const Color(0xFFEF4444) : Colors.white,
                label: '$_likeCount',
                onTap: _toggleLike,
              ),
              const SizedBox(height: 20),

              // Comments button
              _SidebarAction(
                icon: Icons.mode_comment_outlined,
                iconColor: Colors.white,
                label: '${widget.post.commentCount}',
                onTap: _openCommentsSheet,
              ),
              const SizedBox(height: 20),

              // Share button
              _SidebarAction(
                icon: Icons.share_rounded,
                iconColor: Colors.white,
                label: 'Share',
                onTap: _sharePost,
              ),
              const SizedBox(height: 20),

              // Use Audio button
              _SidebarAction(
                icon: Icons.music_video_rounded,
                iconColor: Colors.white,
                label: 'Use Audio',
                onTap: () {
                  if (widget.post.audioId != null) {
                    Navigator.of(context).pushNamed(
                      '/create-echo',
                      arguments: {
                        'audioId': widget.post.audioId!,
                        'audioTitle': widget.post.audioTitle ?? 'Original audio',
                        'audioAuthorId': widget.post.audioAuthorId,
                      },
                    );
                  } else {
                    Navigator.of(context).pushNamed('/create-echo');
                  }
                },
              ),
              const SizedBox(height: 25),

              if (_isPostAuthor) ...[
                _SidebarAction(
                  icon: Icons.photo_camera_back_outlined,
                  iconColor: Colors.white,
                  label: 'Cover',
                  onTap: _showCoverMenu,
                ),
                const SizedBox(height: 20),
              ],

              // Spinning record disc simulation
              GestureDetector(
                onTap: () {
                  if (widget.post.audioId != null) {
                    Navigator.of(context).pushNamed(
                      '/audio-page',
                      arguments: {
                        'audioId': widget.post.audioId!,
                        'audioTitle': widget.post.audioTitle ?? 'Original audio',
                        'audioAuthorId': widget.post.audioAuthorId,
                      },
                    );
                  }
                },
                child: _SpinningDisc(avatarUrl: widget.post.authorAvatarUrl),
              ),
            ],
          ),
        ),

        // ── Single Tap Play/Pause Feedback ──────────────────────────────────
        if (_showPlayOverlay)
          Center(
            child: AnimatedOpacity(
              opacity: _showPlayOverlay ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 150),
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: Icon(_overlayIcon, color: Colors.white, size: 36),
              ),
            ),
          ),

        // ── Double Tap Like Heart Animation ──────────────────────────────────
        if (_showHeartAnimation)
          Center(
            child: ScaleTransition(
              scale: _heartScale,
              child: const Icon(
                Icons.favorite_rounded,
                color: Color(0xFFEF4444),
                size: 110,
                shadows: [
                  Shadow(
                    blurRadius: 16,
                    color: Colors.black45,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SidebarAction extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;


  const _SidebarAction({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.35),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              shadows: [Shadow(blurRadius: 4, color: Colors.black54)],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpinningDisc extends StatefulWidget {
  final String? avatarUrl;
  const _SpinningDisc({this.avatarUrl});

  @override
  State<_SpinningDisc> createState() => _SpinningDiscState();
}

class _SpinningDiscState extends State<_SpinningDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _anim,
      child: Container(
        width: 38,
        height: 38,
        padding: const EdgeInsets.all(5),
        decoration: const BoxDecoration(
          color: Colors.black,
          shape: BoxShape.circle,
          gradient: SweepGradient(
            colors: [Colors.black, Colors.grey, Colors.black],
          ),
        ),
        child: ClipOval(
          child: widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty
              ? Image.network(
                  widget.avatarUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.music_note_rounded, color: Colors.white, size: 14),
                )
              : const Icon(Icons.music_note_rounded, color: Colors.white, size: 14),
        ),
      ),
    );
  }
}

class _EchoCommentsSheet extends StatefulWidget {
  final String postId;
  final String postAuthorId;
  final String? postRealAuthorId;
  const _EchoCommentsSheet({
    required this.postId,
    required this.postAuthorId,
    this.postRealAuthorId,
  });

  @override
  State<_EchoCommentsSheet> createState() => _EchoCommentsSheetState();
}

class _EchoCommentsSheetState extends State<_EchoCommentsSheet> {
  final _commentController = TextEditingController();
  final _commentFocusNode = FocusNode();
  bool _isSending = false;

  String? _replyingToCommentId;
  String? _replyingToUsername;

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  void _submitComment() async {
    final text = _commentController.text.trim();
    final user = FirebaseAuth.instance.currentUser;
    if (text.isEmpty || user == null) return;

    setState(() => _isSending = true);

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final ud = userDoc.data() ?? {};

      final username = ud['username'] != null
          ? (ud['username'] as String).startsWith('@')
              ? ud['username'] as String
              : '@${ud['username']}'
          : '@${user.email?.split('@')[0] ?? 'user'}';
      final displayName = ud['name'] ?? user.displayName ?? 'Anonymous';

      final postRef = FirebaseFirestore.instance.collection('posts').doc(widget.postId);

      if (_replyingToCommentId != null) {
        final commentRef = postRef.collection('comments').doc(_replyingToCommentId);
        final batch = FirebaseFirestore.instance.batch();

        final replyData = {
          'id': FirebaseFirestore.instance.collection('posts').doc().id,
          'authorId': user.uid,
          'authorName': displayName,
          'authorUsername': username,
          'authorAvatar': user.photoURL ?? '',
          'content': text,
          'createdAt': DateTime.now().toIso8601String(),
        };

        batch.update(commentRef, {
          'replies': FieldValue.arrayUnion([replyData]),
        });
        batch.update(postRef, {'commentCount': FieldValue.increment(1)});
        await batch.commit();

        try {
          final postSnap = await postRef.get();
          final postData = postSnap.data() ?? {};
          final recipientId = postData['authorId'] as String?;
          if (recipientId != null) {
            await NotificationService.sendNotification(
              recipientId: recipientId,
              type: 'comment',
              title: '$displayName replied to a comment on your Echo',
              subtitle: text,
              relatedId: widget.postId,
            );
          }
        } catch (_) {}

        setState(() {
          _replyingToCommentId = null;
          _replyingToUsername = null;
        });
      } else {
        final commentRef = postRef.collection('comments').doc();
        final batch = FirebaseFirestore.instance.batch();

        batch.set(commentRef, {
          'authorId': user.uid,
          'authorName': displayName,
          'authorUsername': username,
          'authorAvatar': user.photoURL ?? '',
          'content': text,
          'createdAt': FieldValue.serverTimestamp(),
          'likeCount': 0,
          'likedBy': [],
          'replies': [],
        });
        batch.update(postRef, {'commentCount': FieldValue.increment(1)});
        await batch.commit();

        try {
          final postSnap = await postRef.get();
          final postData = postSnap.data() ?? {};
          final recipientId = postData['authorId'] as String?;
          if (recipientId != null) {
            await NotificationService.sendNotification(
              recipientId: recipientId,
              type: 'comment',
              title: '$displayName commented on your Echo',
              subtitle: text,
              relatedId: widget.postId,
            );
          }
        } catch (_) {}
      }

      _commentController.clear();
      _commentFocusNode.unfocus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _toggleLikeComment(String commentId, Map<String, dynamic> data) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final commentRef = FirebaseFirestore.instance
        .collection('posts')
        .doc(widget.postId)
        .collection('comments')
        .doc(commentId);

    final List likedBy = data['likedBy'] ?? [];
    final isLiked = likedBy.contains(user.uid);

    try {
      if (isLiked) {
        await commentRef.update({
          'likedBy': FieldValue.arrayRemove([user.uid]),
          'likeCount': FieldValue.increment(-1),
        });
      } else {
        await commentRef.update({
          'likedBy': FieldValue.arrayUnion([user.uid]),
          'likeCount': FieldValue.increment(1),
        });
      }
    } catch (e) {
      debugPrint('Error toggling comment like: $e');
    }
  }

  void _deleteComment(String commentId) async {
    final c = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? c.surface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete Comment?', style: TextStyle(fontWeight: FontWeight.w700, color: isDark ? c.textHi : const Color(0xFF1E293B), fontSize: 16)),
        content: const Text('Are you sure you want to delete this comment?', style: TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: isDark ? c.textMuted : const Color(0xFF64748B))),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              try {
                final postRef = FirebaseFirestore.instance.collection('posts').doc(widget.postId);
                final batch = FirebaseFirestore.instance.batch();
                batch.delete(postRef.collection('comments').doc(commentId));
                batch.update(postRef, {'commentCount': FieldValue.increment(-1)});
                await batch.commit();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Comment deleted.'), behavior: SnackBarBehavior.floating),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to delete comment: $e'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
                  );
                }
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _deleteReply(String commentId, Map<String, dynamic> replyMap) async {
    final c = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? c.surface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete Reply?', style: TextStyle(fontWeight: FontWeight.w700, color: isDark ? c.textHi : const Color(0xFF1E293B), fontSize: 16)),
        content: const Text('Are you sure you want to delete this reply?', style: TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: isDark ? c.textMuted : const Color(0xFF64748B))),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              try {
                final postRef = FirebaseFirestore.instance.collection('posts').doc(widget.postId);
                final batch = FirebaseFirestore.instance.batch();
                batch.update(postRef.collection('comments').doc(commentId), {
                  'replies': FieldValue.arrayRemove([replyMap]),
                });
                batch.update(postRef, {'commentCount': FieldValue.increment(-1)});
                await batch.commit();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Reply deleted.'), behavior: SnackBarBehavior.floating),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to delete reply: $e'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
                  );
                }
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _buildActionChip({
    required IconData icon,
    required String label,
    required Color color,
    required Color bg,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final paddingBottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: paddingBottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.65,
        child: Column(
          children: [
            // Header handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 8, bottom: 8),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Text(
                    'Comments',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: c.textHi,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),

            // List of comments
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('posts')
                    .doc(widget.postId)
                    .collection('comments')
                    .orderBy('createdAt', descending: true)
                    .snapshots(),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: Text('Error: ${snap.error}', style: const TextStyle(fontSize: 12)),
                    );
                  }
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snap.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.chat_bubble_outline_rounded, size: 36, color: c.border),
                          const SizedBox(height: 8),
                          Text(
                            'Be the first to share your thoughts!',
                            style: TextStyle(color: c.textMuted, fontSize: 13),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, index) {
                      final cmtId = docs[index].id;
                      final data = docs[index].data() as Map<String, dynamic>;
                      final authorName = data['authorName'] ?? 'Anonymous';
                      final authorUsername = data['authorUsername'] ?? '@user';
                      final content = data['content'] ?? '';
                      final avatar = data['authorAvatar'] as String?;
                      final authorId = data['authorId'] as String?;

                      final likedBy = data['likedBy'] as List? ?? [];
                      final likeCount = (data['likeCount'] as num?)?.toInt() ?? 0;
                      final replies = data['replies'] as List? ?? [];
                      final isLiked = likedBy.contains(myUid);

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CustomAvatar(
                            name: authorName,
                            imageUrl: avatar,
                            userId: authorId,
                            radius: 15,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      authorName,
                                      style: TextStyle(
                                        color: c.textHi,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: Text(
                                        '·',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.textMuted,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    LiveUsername(
                                      userId: authorId,
                                      fallback: authorUsername,
                                      style: TextStyle(
                                        color: c.textMuted,
                                        fontSize: 10,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (authorId == myUid || widget.postAuthorId == myUid || widget.postRealAuthorId == myUid)
                                      GestureDetector(
                                        onTap: () => _deleteComment(cmtId),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          color: Colors.transparent,
                                          child: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 16,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  content,
                                  style: TextStyle(color: c.textSecondary, fontSize: 13),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    _buildActionChip(
                                      icon: isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                      label: likeCount > 0 ? '$likeCount' : 'Like',
                                      color: isLiked ? Colors.redAccent : c.textMuted,
                                      bg: isLiked ? Colors.redAccent.withValues(alpha: 0.08) : c.field,
                                      onTap: () => _toggleLikeComment(cmtId, data),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildActionChip(
                                      icon: Icons.chat_bubble_outline_rounded,
                                      label: 'Reply',
                                      color: c.primary,
                                      bg: c.primary.withValues(alpha: 0.08),
                                      onTap: () {
                                        setState(() {
                                          _replyingToCommentId = cmtId;
                                          _replyingToUsername = authorName;
                                        });
                                        _commentFocusNode.requestFocus();
                                      },
                                    ),
                                  ],
                                ),

                                // Indented Nested replies
                                if (replies.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
                                    decoration: BoxDecoration(
                                      border: Border(left: BorderSide(color: c.border.withValues(alpha: 0.5), width: 1.5)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: replies.map<Widget>((replyMap) {
                                        final reply = replyMap as Map<String, dynamic>;
                                        final rAuthorName = reply['authorName'] ?? 'Anonymous';
                                        final rAuthorUsername = reply['authorUsername'] ?? '@user';
                                        final rContent = reply['content'] ?? '';
                                        final rAvatar = reply['authorAvatar'] ?? '';
                                        final rAuthorId = reply['authorId'] ?? '';

                                        final canDeleteReply = rAuthorId == myUid || authorId == myUid || widget.postAuthorId == myUid || widget.postRealAuthorId == myUid;

                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 4),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              CustomAvatar(
                                                name: rAuthorName,
                                                radius: 8,
                                                imageUrl: rAvatar.isNotEmpty ? rAvatar : null,
                                                userId: rAuthorId,
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Text(
                                                          rAuthorName,
                                                          style: TextStyle(
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 10,
                                                            color: c.textHi,
                                                          ),
                                                        ),
                                                        const SizedBox(width: 4),
                                                        Padding(
                                                          padding: const EdgeInsets.only(top: 1),
                                                          child: Text('·', style: TextStyle(fontSize: 9, color: c.textMuted, fontWeight: FontWeight.bold)),
                                                        ),
                                                        const SizedBox(width: 4),
                                                        LiveUsername(
                                                          userId: rAuthorId,
                                                          fallback: rAuthorUsername,
                                                          style: TextStyle(fontSize: 8, color: c.textMuted),
                                                        ),
                                                        const Spacer(),
                                                        if (canDeleteReply)
                                                          GestureDetector(
                                                            onTap: () => _deleteReply(cmtId, reply),
                                                            child: const Icon(
                                                              Icons.delete_outline_rounded,
                                                              size: 12,
                                                              color: Colors.redAccent,
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      rContent,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        height: 1.3,
                                                        color: c.textSecondary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),

            // Comment textfield at bottom
            const Divider(height: 1),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_replyingToCommentId != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: c.primary.withValues(alpha: 0.06),
                      border: Border(top: BorderSide(color: c.border)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.reply_rounded, size: 16, color: c.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Replying to @$_replyingToUsername',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textHi,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _replyingToCommentId = null;
                              _replyingToUsername = null;
                            });
                          },
                          child: Icon(Icons.close_rounded, size: 16, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  color: c.surface,
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.field,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: c.border, width: 0.8),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: TextField(
                            controller: _commentController,
                            focusNode: _commentFocusNode,
                            style: TextStyle(color: c.textPrimary, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Share your feedback...',
                              hintStyle: TextStyle(color: c.textMuted),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _isSending ? null : _submitComment,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: c.primary,
                            shape: BoxShape.circle,
                          ),
                          child: _isSending
                              ? const Center(
                                  child: SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 1.5),
                                  ),
                                )
                              : const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PulseLoader extends StatefulWidget {
  const _PulseLoader();

  @override
  State<_PulseLoader> createState() => _PulseLoaderState();
}

class _PulseLoaderState extends State<_PulseLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.85, end: 1.15).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _animation,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.25),
            width: 1.5,
          ),
        ),
        child: const Icon(
          Icons.music_note_rounded,
          color: Colors.white,
          size: 32,
        ),
      ),
    );
  }
}

