import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/n2n_profile.dart';
import '../../core/parsers/profile_codec.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import 'profile_editor_dialog.dart';

class ProfilesPage extends ConsumerWidget {
  const ProfilesPage({super.key});

  Future<void> _importJson(BuildContext context, WidgetRef ref) async {
    try {
      final FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        return;
      }
      final PlatformFile picked = result.files.single;
      String content = '';
      if (picked.bytes != null) {
        content = utf8.decode(picked.bytes!);
      } else if (picked.path != null) {
        content = await File(picked.path!).readAsString();
      }
      final List<N2nProfile> parsed = ProfileCodec.decode(content);
      final int count =
          await ref.read(profilesProvider.notifier).importProfiles(parsed);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('成功导入 $count 条配置')),
      );
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导入失败：$e')),
      );
    }
  }

  Future<void> _exportProfile(
    BuildContext context,
    N2nProfile profile,
  ) async {
    try {
      final String jsonText = ProfileCodec.encodeSingle(profile);
      final String safeName = profile.name
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          .trim();
      final String fileName =
          '${safeName.isEmpty ? 'n2nbox_profile' : safeName}.n2nbox.json';
      final Uint8List bytes = Uint8List.fromList(utf8.encode(jsonText));

      final String? savedPath = await FilePicker.platform.saveFile(
        dialogTitle: '导出配置 (JSON)',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: <String>['json'],
        bytes: bytes,
      );
      if (savedPath == null) {
        return;
      }
      // 桌面端 file_picker 返回路径后需显式写入内容
      final File file = File(savedPath);
      if (!file.existsSync() || file.lengthSync() == 0) {
        await file.writeAsBytes(bytes);
      }
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已导出配置：$fileName')),
      );
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导出失败：$e')),
      );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    N2nProfile profile,
  ) async {
    final ProfilesState state = ref.read(profilesProvider);
    if (state.profiles.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少需保留一条配置')),
      );
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('删除配置'),
          content: Text('确定删除配置「${profile.name}」吗？此操作无法撤销。'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await ref.read(profilesProvider.notifier).delete(profile.id);
    }
  }

  Future<void> _addProfile(BuildContext context, WidgetRef ref) async {
    final int nextSeq = ref.read(profilesProvider).profiles.length + 1;
    final N2nProfile? created = await showProfileEditorDialog(
      context,
      initial: N2nProfile.empty(nextSeq),
      isNew: true,
    );
    if (created != null) {
      await ref.read(profilesProvider.notifier).upsert(created);
    }
  }

  Future<void> _editProfile(
    BuildContext context,
    WidgetRef ref,
    N2nProfile profile,
  ) async {
    final N2nProfile? updated = await showProfileEditorDialog(
      context,
      initial: profile,
      isNew: false,
    );
    if (updated != null) {
      await ref.read(profilesProvider.notifier).upsert(updated);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProfilesState state = ref.watch(profilesProvider);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isWide = constraints.maxWidth >= 768;
        final double horizontalPadding = isWide ? 24 : 16;

        return ListView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            14,
            horizontalPadding,
            20,
          ),
          children: <Widget>[
            Row(
              children: <Widget>[
                const Text(
                  '配置',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _importJson(context, ref),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlueSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      '导入',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _addProfile(context, ref),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      '+ 新增',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (isWide && state.profiles.length > 1)
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: state.profiles.map((N2nProfile p) {
                  final double cardWidth =
                      (constraints.maxWidth - horizontalPadding * 2 - 12) / 2;
                  return SizedBox(
                    width: cardWidth,
                    child: _ProfileCard(
                      profile: p,
                      isActive: p.id == state.activeId,
                      onSelect: () =>
                          ref.read(profilesProvider.notifier).select(p.id),
                      onDuplicate: () =>
                          ref.read(profilesProvider.notifier).duplicate(p),
                      onExport: () => _exportProfile(context, p),
                      onEdit: () => _editProfile(context, ref, p),
                      onDelete: () => _confirmDelete(context, ref, p),
                    ),
                  );
                }).toList(),
              )
            else
              ...state.profiles.map(
                (N2nProfile p) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ProfileCard(
                    profile: p,
                    isActive: p.id == state.activeId,
                    onSelect: () =>
                        ref.read(profilesProvider.notifier).select(p.id),
                    onDuplicate: () =>
                        ref.read(profilesProvider.notifier).duplicate(p),
                    onExport: () => _exportProfile(context, p),
                    onEdit: () => _editProfile(context, ref, p),
                    onDelete: () => _confirmDelete(context, ref, p),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.isActive,
    required this.onSelect,
    required this.onDuplicate,
    required this.onExport,
    required this.onEdit,
    required this.onDelete,
  });

  final N2nProfile profile;
  final bool isActive;
  final VoidCallback onSelect;
  final VoidCallback onDuplicate;
  final VoidCallback onExport;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final CipherOption cipher = getCipherOption(profile.cipher);

    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isActive ? AppColors.primaryBlue : Colors.transparent,
          width: isActive ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isActive
                          ? AppColors.primaryBlue
                          : Colors.transparent,
                      border: Border.all(
                        color: isActive
                            ? AppColors.primaryBlue
                            : const Color(0xFFD0D5DD),
                        width: 1.8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                profile.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryBlueSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                profile.version,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isActive ? '当前选中配置' : '点击选中该配置',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isActive
                                ? AppColors.primaryBlue
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '节点: ${profile.supernode.isEmpty ? '未填写' : profile.supernode} · 组名: ${profile.community}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '加密: ${cipher.label} · IP: ${profile.ipv4Cidr.isEmpty ? 'DHCP' : profile.ipv4Cidr}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  _CardActionChip(
                    label: '复制',
                    bgColor: const Color(0xFFF2F4F7),
                    textColor: AppColors.textPrimary,
                    onTap: onDuplicate,
                  ),
                  const SizedBox(width: 8),
                  _CardActionChip(
                    label: '导出',
                    bgColor: AppColors.greenSoft,
                    textColor: AppColors.greenText,
                    onTap: onExport,
                  ),
                  const SizedBox(width: 8),
                  _CardActionChip(
                    label: '编辑',
                    bgColor: AppColors.primaryBlueSoft,
                    textColor: AppColors.primaryBlue,
                    onTap: onEdit,
                  ),
                  const SizedBox(width: 8),
                  _CardActionChip(
                    label: '删除',
                    bgColor: AppColors.dangerSoft,
                    textColor: AppColors.danger,
                    onTap: onDelete,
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

class _CardActionChip extends StatelessWidget {
  const _CardActionChip({
    required this.label,
    required this.bgColor,
    required this.textColor,
    required this.onTap,
  });

  final String label;
  final Color bgColor;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
