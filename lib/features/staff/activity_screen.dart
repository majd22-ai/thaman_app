import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';

/// الواجهة 11: شاشة مستقلة لسجل أنشطة المستخدمين (فُصلت من شاشة المناوبين).
class ActivityScreen extends StatelessWidget {
  final String? userId;
  const ActivityScreen({super.key, this.userId});

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final targetUser = userId == null
        ? null
        : s.users.where((u) => u.id == userId).firstOrNull;
    final activities = s.activities
        .where((a) => userId == null || a.userId == userId)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          targetUser == null
              ? 'نشاط المستخدمين'
              : 'نشاط ${targetUser.name}',
        ),
      ),
      body: PageBody(
        children: [
          SectionTitle(
            title: targetUser == null ? 'جميع الأنشطة' : 'سجل المستخدم',
          ),
          const SizedBox(height: 6),
          Text(
            '${activities.length} عملية مسجّلة خلال هذه الجلسة التجريبية.',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 16),
          if (activities.isEmpty)
            const EmptyState(
              title: 'لا يوجد نشاط بعد',
              message: 'ستظهر هنا جميع عمليات الإضافة والتعديل والحذف خلال الجلسة.',
              icon: Icons.manage_history,
            ),
          ...activities.map(
            (a) => Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.deep,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.history, color: AppColors.gold),
                ),
                title: Text(
                  a.description,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${a.userName} · ${dateTimeLabel(a.at)}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
