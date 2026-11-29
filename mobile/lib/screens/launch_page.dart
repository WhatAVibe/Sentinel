import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class LaunchPage extends StatelessWidget {
  const LaunchPage({super.key});

  Future<void> _launch(BuildContext context, LaunchEntry entry) async {
    final state = context.read<AppState>();
    if (state.busy) return;
    final pc = state.session?.displayName ?? state.device?.name ?? 'this PC';
    final confirmed = await confirmAction(
      context,
      title: 'Launch ${entry.name}?',
      message: 'This starts ${entry.name} on $pc. It must be in the PC\'s Remote Launch list.',
      confirmLabel: 'Launch',
    );
    if (!confirmed || !context.mounted) return;

    final code = await showCodeSheet(
      context,
      title: 'Confirm ${entry.name}',
      actionLabel: 'Launch app',
    );
    if (code == null || !context.mounted) return;

    final result = await state.command(
      'remote_launch',
      args: {'entry_id': entry.id},
      code: code,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.ok
            ? '${entry.name} launched on $pc'
            : friendlyError(result.error)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final entries = state.launchEntries;

    return RefreshIndicator(
      onRefresh: state.refreshLaunchEntries,
      color: C.accent,
      backgroundColor: C.surface,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          CardBox(
            color: C.elevated,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: C.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.rocket_launch_rounded, color: C.accent, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Remote Launch',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      SizedBox(height: 3),
                      Text(
                        'Only apps added on the PC can start. Every launch needs the 6-digit code.',
                        style: TextStyle(fontSize: 11, color: C.muted, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            CardBox(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
                child: Column(
                  children: [
                    const Icon(Icons.apps_rounded, size: 30, color: C.muted),
                    const SizedBox(height: 10),
                    const Text('No apps configured',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 5),
                    Text(
                      state.connected
                          ? 'On the PC: Sentinel → Settings → Security → Remote Launch → Manage apps.'
                          : 'The PC is offline. You can still see the list once it reconnects.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11, color: C.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: entries.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.55,
              ),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return _AppTile(
                  entry: entry,
                  onTap: state.connected ? () => _launch(context, entry) : null,
                );
              },
            ),
          const SizedBox(height: 14),
          const Text(
            'Paths and arguments stay on the PC. The relay only stores the entry ID, name and icon.',
            style: TextStyle(fontSize: 10.5, color: C.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  final LaunchEntry entry;
  final VoidCallback? onTap;

  const _AppTile({required this.entry, this.onTap});

  @override
  Widget build(BuildContext context) {
    final bytes = entry.iconBytes;
    return CardBox(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: C.elevated,
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: bytes == null
                    ? const Icon(Icons.apps_rounded, color: C.accent, size: 24)
                    : Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
              ),
              const SizedBox(height: 10),
              Text(
                entry.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Icon(
                    onTap == null ? Icons.cloud_off_rounded : Icons.touch_app_rounded,
                    size: 12,
                    color: onTap == null ? C.warning : C.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    onTap == null ? 'PC offline' : 'Tap to launch',
                    style: TextStyle(
                      fontSize: 10,
                      color: onTap == null ? C.warning : C.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
