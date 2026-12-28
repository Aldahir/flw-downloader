import 'package:flutter/material.dart';
import '../services/player_service.dart';
import '../theme/app_tokens.dart';
import '../views/now_playing_audio_view.dart';
import '../views/now_playing_video_view.dart';

/// Barra com o que está a tocar; toca-lhe para abrir o leitor.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final service = PlayerService.instance;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final item = service.current;
        if (item == null) return const SizedBox.shrink();
        return Material(
          color: AppColors.dark,
          child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => service.showsVideo
                    ? NowPlayingVideoView(item: item)
                    : NowPlayingAudioView(item: item))),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StreamBuilder<Duration>(
                  stream: service.player.positionStream,
                  builder: (context, snapshot) {
                    final total =
                        service.player.duration?.inMilliseconds ?? 0;
                    final at = snapshot.data?.inMilliseconds ?? 0;
                    return LinearProgressIndicator(
                      value: total > 0 ? (at / total).clamp(0.0, 1.0) : 0,
                      minHeight: 2,
                      color: AppColors.accentMid,
                      backgroundColor: AppColors.darkRaised,
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md, vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.music_note_rounded,
                          color: Colors.white70),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        color: Colors.white,
                        tooltip: service.isPlaying ? 'Pausar' : 'Tocar',
                        icon: Icon(service.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded),
                        onPressed: service.toggle,
                      ),
                      IconButton(
                        color: Colors.white,
                        tooltip: 'Seguinte',
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: service.player.hasNext
                            ? service.player.seekToNext
                            : null,
                      ),
                      IconButton(
                        color: Colors.white70,
                        tooltip: 'Fechar leitor',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: service.stop,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
