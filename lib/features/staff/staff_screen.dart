import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/session_models.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';

class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return PageBody(
      children: [
        const SectionTitle(title: 'المناوبون والمستخدمون'),
        const SizedBox(height: 8),
        const Text('حسابات وصلاحيات تجريبية لإدارة الأسعار فقط.'),
        const SizedBox(height: 18),
        if (!s.canManage) const ViewerNotice(),
        if (s.canManage)
          FilledButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const UserEditorDialog(),
            ),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('إضافة مستخدم'),
          ),
        const SizedBox(height: 16),
        ...s.users.map(
          (u) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppColors.deep,
                        child: Icon(
                          u.role == UserRole.manager
                              ? Icons.admin_panel_settings_outlined
                              : Icons.visibility_outlined,
                          color: AppColors.gold,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          u.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (u.id == s.currentUser.id)
                        const Chip(
                          label: Text('الحالي', style: TextStyle(fontSize: 10)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    u.role.label,
                    style: const TextStyle(color: AppColors.gold),
                  ),
                  Text(
                    u.role.permissions,
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ActivityScreen(userId: u.id),
                          ),
                        ),
                        icon: const Icon(Icons.history, size: 18),
                        label: const Text('عرض النشاط'),
                      ),
                      if (s.canManage)
                        TextButton.icon(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => UserEditorDialog(user: u),
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('تعديل'),
                        ),
                      if (s.canManage && u.id != s.currentUser.id)
                        TextButton.icon(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('حذف'),
                          onPressed: () async {
                            if (!await confirmAction(
                              context,
                              'حذف المستخدم؟',
                              'حذف ${u.name} مع الاحتفاظ بسجل نشاطه؟',
                            )) {
                              return;
                            }
                            try {
                              s.deleteUser(u.id);
                            } catch (e) {
                              if (context.mounted) {
                                showMessage(context, errorMessage(e));
                              }
                            }
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const ActivityScreen()),
          ),
          icon: const Icon(Icons.manage_history),
          label: const Text('جميع أنشطة المستخدمين'),
        ),
      ],
    );
  }
}

class UserEditorDialog extends StatefulWidget {
  final AppUser? user;
  const UserEditorDialog({super.key, this.user});
  @override
  State<UserEditorDialog> createState() => _UserEditorDialogState();
}

class _UserEditorDialogState extends State<UserEditorDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user?.name ?? '');
  late UserRole _role = widget.user?.role ?? UserRole.viewer;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return AlertDialog(
      title: Text(widget.user == null ? 'إضافة مستخدم' : 'تعديل المستخدم'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                enabled: s.canManage,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'اسم المستخدم'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'أدخل الاسم' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<UserRole>(
                initialValue: _role,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الدور'),
                items: UserRole.values
                    .map(
                      (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                    )
                    .toList(),
                onChanged: s.canManage && widget.user?.id != s.currentUser.id
                    ? (v) => setState(() => _role = v!)
                    : null,
              ),
              const SizedBox(height: 16),
              Text(_role.permissions),
              if (widget.user?.id == s.currentUser.id)
                const Text(
                  'لا يمكن تغيير دور المستخدم الحالي.',
                  style: TextStyle(fontSize: 11),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: !s.canManage
              ? null
              : () {
                  if (!_form.currentState!.validate()) return;
                  try {
                    s.saveUser(
                      AppUser(
                        id: widget.user?.id ?? s.newId(),
                        name: _name.text,
                        role: _role,
                      ),
                      isNew: widget.user == null,
                    );
                    Navigator.pop(context);
                  } catch (e) {
                    showMessage(context, errorMessage(e));
                  }
                },
          child: const Text('حفظ المستخدم'),
        ),
      ],
    );
  }
}

class ActivityScreen extends StatelessWidget {
  final String? userId;
  const ActivityScreen({super.key, this.userId});
  @override
  Widget build(BuildContext context) {
    final activities = SessionScope.of(
      context,
    ).activities.where((a) => userId == null || a.userId == userId).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('نشاط المستخدمين')),
      body: PageBody(
        children: [
          if (activities.isEmpty)
            const EmptyState(
              title: 'لا يوجد نشاط بعد',
              message: 'ستظهر هنا عمليات الإدارة المحلية.',
              icon: Icons.manage_history,
            ),
          ...activities.map(
            (a) => Card(
              child: ListTile(
                leading: const Icon(Icons.history, color: AppColors.gold),
                title: Text(a.description),
                subtitle: Text('${a.userName}\n${dateTimeLabel(a.at)}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
