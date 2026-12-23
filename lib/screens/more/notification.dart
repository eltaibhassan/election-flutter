import 'package:election/utils/widget/refresh_notice.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/controllers/root_controller.dart';
import 'package:election/screens/home/root_screen.dart';
import 'package:election/screens/more/profile/user_setting.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:election/utils/widget/api_failure.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/models/notification.dart';
import 'package:election/utils/widget/header.dart';
import 'package:election/utils/widget/platform_restricted.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) NotificationController.instance.getNotifications();
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    final controller = NotificationController.instance;

    return RefreshNotice(
      child: Scaffold(
        appBar: MyAppHeader(title: "التنبيهات".tr, width: size.width),

        // appBar: AppBar(title: const Text('التنبيهات'), centerTitle: true),
        body: PlatformRestrictionGate(
          child: Obx(() {
            final isLoading = controller.isLoading;
            final items =
                controller.notifications?.data ?? <NotificationModel>[];

            if (isLoading && items.isEmpty) {
              return const _NotificationsLoadingView();
            }

            if (controller.errorKey.value != null) {
              return ApiFailure(
                message: controller.errorKey.value!,
                onRetry: controller.getNotifications,
              );
            }

            return RefreshIndicator(
              onRefresh: () async {
                await controller.getNotifications();
              },
              child: items.isEmpty
                  ? const _NotificationsEmptyView()
                  : Column(
                      children: [
                        _NotificationsSummaryBar(items: items),
                        Expanded(
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              final item = items[index];
                              return _NotificationTile(item: item);
                            },
                          ),
                        ),
                      ],
                    ),
            );
          }),
        ),
      ),
    );
  }
}

class _NotificationsSummaryBar extends StatelessWidget {
  final List<NotificationModel> items;

  const _NotificationsSummaryBar({required this.items});

  @override
  Widget build(BuildContext context) {
    final unreadCount = items.where((e) => !e.isSeen).length;
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.primary.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.notifications_active_outlined, color: c.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              unreadCount > 0
                  ? 'لديك $unreadCount تنبيه غير مقروء'
                  : 'كل التنبيهات مقروءة',
              style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final NotificationModel item;

  const _NotificationTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    final bool isRead = item.isSeen;
    final String title = item.title;
    final String body = item.desc;
    final String type = (item.urlType).trim();
    final DateTime createdAt = item.createdAt;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          final url = item.url.trim();
          if (url.isEmpty) {
            showDialog(
              context: context,
              builder: (_) => AlertDialog(
                title: Text(title),
                content: Text(body),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('close'.tr),
                  ),
                ],
              ),
            );
          } else if (type == 'external') {
            final uri = Uri.tryParse(url);
            if (uri == null ||
                !{'http', 'https'}.contains(uri.scheme) ||
                uri.host.isEmpty) {
              buildSnackError(desc: 'unable_to_open_file'.tr);
              return;
            }
            launchUrl(uri, mode: LaunchMode.externalApplication)
                .then((opened) {
                  if (!opened) buildSnackError(desc: 'unable_to_open_file'.tr);
                })
                .catchError((Object _) {
                  buildSnackError(desc: 'unable_to_open_file'.tr);
                });
          } else if (url == '/profile' || url == 'profile') {
            Get.to(() => const UserSettings());
          } else if ({'/', '/home', 'home', '/polls', 'polls'}.contains(url)) {
            WelcomeController.instance.currentIndex.value =
                url.contains('polls') ? 1 : 0;
            Get.offAll(() => const RootScreen());
          } else {
            buildSnackError(desc: 'NOT_FOUND'.tr);
          }
        },
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isRead
                ? c.surfaceContainerLowest
                : c.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isRead
                  ? c.outlineVariant.withValues(alpha: 0.35)
                  : c.primary.withValues(alpha: 0.20),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _NotificationIcon(type: type, isRead: isRead),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title.isEmpty ? 'بدون عنوان' : title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.titleSmall?.copyWith(
                              fontWeight: isRead
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!isRead) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: c.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      body.isEmpty ? 'لا يوجد محتوى للتنبيه' : body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyMedium?.copyWith(
                        color: c.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (type.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: c.surfaceContainerHighest.withValues(
                                alpha: 0.65,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              type,
                              style: t.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        const Spacer(),
                        Text(
                          _formatTimeAgo(createdAt),
                          style: t.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationIcon extends StatelessWidget {
  final String type;
  final bool isRead;

  const _NotificationIcon({required this.type, required this.isRead});

  IconData _resolveIcon() {
    switch (type) {
      case 'ElectionStage':
        return Icons.how_to_vote_outlined;
      case 'Candidate':
        return Icons.person_outline_rounded;
      case 'Vote':
        return Icons.ballot_outlined;
      case 'Result':
        return Icons.emoji_events_outlined;
      case 'Message':
        return Icons.chat_bubble_outline_rounded;
      case 'System':
        return Icons.settings_outlined;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: isRead
            ? c.surfaceContainerHighest.withValues(alpha: 0.55)
            : c.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        _resolveIcon(),
        color: isRead ? c.onSurfaceVariant : c.primary,
      ),
    );
  }
}

class _NotificationsEmptyView extends StatelessWidget {
  const _NotificationsEmptyView();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.18),
        Icon(Icons.notifications_off_outlined, size: 84, color: c.outline),
        const SizedBox(height: 18),
        Text(
          'لا توجد تنبيهات',
          textAlign: TextAlign.center,
          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'عند وصول أي تنبيهات جديدة ستظهر هنا',
          textAlign: TextAlign.center,
          style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _NotificationsLoadingView extends StatelessWidget {
  const _NotificationsLoadingView();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: 7,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, _) {
        return Container(
          height: 96,
          decoration: BoxDecoration(
            color: c.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(18),
          ),
        );
      },
    );
  }
}

String _formatTimeAgo(DateTime? date) {
  if (date == null) return '';

  final diff = DateTime.now().difference(date);

  if (diff.inSeconds < 60) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
  return '${date.day}/${date.month}/${date.year}';
}
