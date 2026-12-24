import 'package:flutter/material.dart';

import '../../core/models/n2n_profile.dart';
import '../../core/theme/app_theme.dart';

/// 配置新增/编辑弹窗，分组清晰留白充足，并根据 v26 / v2 动态调整文案与专有字段
Future<N2nProfile?> showProfileEditorDialog(
  BuildContext context, {
  required N2nProfile initial,
  required bool isNew,
}) {
  return showDialog<N2nProfile>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) {
      return _ProfileEditorDialog(initial: initial, isNew: isNew);
    },
  );
}

class _ProfileEditorDialog extends StatefulWidget {
  const _ProfileEditorDialog({
    required this.initial,
    required this.isNew,
  });

  final N2nProfile initial;
  final bool isNew;

  @override
  State<_ProfileEditorDialog> createState() => _ProfileEditorDialogState();
}

class _ProfileEditorDialogState extends State<_ProfileEditorDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late String _version;
  late String _cipher;
  late int _ipFamily;
  late int _traceLevel;
  late int _relayStance;
  late bool _enableDefaultRoute;
  late bool _enableRouting;
  late bool _enableMulticast;
  late bool _enableCompress;
  late bool _headerEncryption;
  late bool _enableWebSocket;
  late bool _enableGamingMode;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _communityCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _snCtrl;
  late final TextEditingController _sn2Ctrl;
  late final TextEditingController _ipv4Ctrl;
  late final TextEditingController _netmaskCtrl;
  late final TextEditingController _ipv6Ctrl;
  late final TextEditingController _gw4Ctrl;
  late final TextEditingController _gw6Ctrl;
  late final TextEditingController _dnsCtrl;
  late final TextEditingController _macCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _mtuCtrl;
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _routesCtrl;

  @override
  void initState() {
    super.initState();
    final N2nProfile p = widget.initial;
    _version = p.version;
    _cipher = p.cipher;
    _ipFamily = p.ipFamily;
    _traceLevel = p.traceLevel;
    _relayStance = p.relayStance;
    _enableDefaultRoute = p.enableDefaultRoute;
    _enableRouting = p.enableRouting;
    _enableMulticast = p.enableMulticast;
    _enableCompress = p.enableCompress;
    _headerEncryption = p.headerEncryption;
    _enableWebSocket = p.enableWebSocket;
    _enableGamingMode = p.enableGamingMode;

    _nameCtrl = TextEditingController(text: p.name);
    _communityCtrl = TextEditingController(text: p.community);
    _keyCtrl = TextEditingController(text: p.key);
    _snCtrl = TextEditingController(text: p.supernode);
    _sn2Ctrl = TextEditingController(text: p.supernode2);
    _ipv4Ctrl = TextEditingController(text: p.ipv4);
    _netmaskCtrl = TextEditingController(text: p.netmask);
    _ipv6Ctrl = TextEditingController(text: p.ipv6);
    _gw4Ctrl = TextEditingController(text: p.defaultGateway);
    _gw6Ctrl = TextEditingController(text: p.defaultGateway6);
    _dnsCtrl = TextEditingController(text: p.dnsServer);
    _macCtrl = TextEditingController(text: p.mac);
    _portCtrl = TextEditingController(text: p.localPort.toString());
    _mtuCtrl = TextEditingController(text: p.mtu.toString());
    _tokenCtrl = TextEditingController(text: p.token);
    _routesCtrl = TextEditingController(text: p.customRoutes);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _communityCtrl.dispose();
    _keyCtrl.dispose();
    _snCtrl.dispose();
    _sn2Ctrl.dispose();
    _ipv4Ctrl.dispose();
    _netmaskCtrl.dispose();
    _ipv6Ctrl.dispose();
    _gw4Ctrl.dispose();
    _gw6Ctrl.dispose();
    _dnsCtrl.dispose();
    _macCtrl.dispose();
    _portCtrl.dispose();
    _mtuCtrl.dispose();
    _tokenCtrl.dispose();
    _routesCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final int port = int.tryParse(_portCtrl.text.trim()) ?? 0;
    final int mtu = int.tryParse(_mtuCtrl.text.trim()) ?? 1290;
    final N2nProfile updated = widget.initial.copyWith(
      name: _nameCtrl.text.trim(),
      version: _version,
      community: _communityCtrl.text.trim(),
      key: _keyCtrl.text,
      cipher: _cipher,
      supernode: _snCtrl.text.trim(),
      supernode2: _sn2Ctrl.text.trim(),
      ipv4: _ipv4Ctrl.text.trim(),
      netmask: _netmaskCtrl.text.trim().isEmpty
          ? '255.255.255.0'
          : _netmaskCtrl.text.trim(),
      ipv6: _ipv6Ctrl.text.trim(),
      defaultGateway: _gw4Ctrl.text.trim(),
      defaultGateway6: _gw6Ctrl.text.trim(),
      dnsServer: _dnsCtrl.text.trim(),
      mac: _macCtrl.text.trim().isEmpty
          ? generateRandomMac()
          : _macCtrl.text.trim(),
      ipFamily: _ipFamily,
      localPort: port < 0 ? 0 : port,
      traceLevel: _traceLevel,
      enableDefaultRoute: _enableDefaultRoute,
      customRoutes: _routesCtrl.text,
      mtu: mtu > 0 ? mtu : 1290,
      enableMulticast: _enableMulticast,
      enableCompress: _enableCompress,
      enableRouting: _enableRouting,
      headerEncryption: _headerEncryption,
      token: _tokenCtrl.text.trim(),
      enableWebSocket: _enableWebSocket,
      enableGamingMode: _enableGamingMode,
      relayStance: _relayStance,
    );
    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    final bool isV2 = _version == 'v2';
    final Size screenSize = MediaQuery.of(context).size;
    final double dialogWidth = (screenSize.width - 48).clamp(320.0, 560.0);
    final double maxBodyHeight = (screenSize.height * 0.72).clamp(320.0, 680.0);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: SizedBox(
        width: dialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 顶部标题栏
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 20, 14),
              child: Row(
                children: <Widget>[
                  Text(
                    widget.isNew ? '新增配置' : '编辑配置',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlueSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isV2 ? 'v2' : 'v26',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // 中间滚动表单区（顶部留出足够间距，防止浮动标签被裁切）
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxBodyHeight),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const _SectionTitle('基本信息'),
                      const SizedBox(height: 12),
                      _buildField(
                        controller: _nameCtrl,
                        label: '配置名称',
                        validator: (String? v) =>
                            (v == null || v.trim().isEmpty) ? '请输入配置名称' : null,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _version,
                              isExpanded: true,
                              decoration: _inputDecoration('内核版本'),
                              items: const <DropdownMenuItem<String>>[
                                DropdownMenuItem<String>(
                                  value: 'v26',
                                  child: Text('v26 (n2n6 双栈)'),
                                ),
                                DropdownMenuItem<String>(
                                  value: 'v2',
                                  child: Text('v2 (v2.8.2)'),
                                ),
                              ],
                              onChanged: (String? v) {
                                if (v != null) {
                                  setState(() => _version = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _cipher,
                              isExpanded: true,
                              decoration: _inputDecoration('加密方式'),
                              items: kCipherOptions
                                  .map(
                                    (CipherOption opt) =>
                                        DropdownMenuItem<String>(
                                      value: opt.value,
                                      child: Text(opt.label),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (String? v) {
                                if (v != null) {
                                  setState(() => _cipher = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _snCtrl,
                        label: '中心节点 (host:port)',
                        validator: (String? v) =>
                            (v == null || v.trim().isEmpty)
                                ? '请输入中心节点地址'
                                : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _sn2Ctrl,
                        label: isV2 ? '备用中心节点（可选）' : '备用 / 兄弟节点（可选）',
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _buildField(
                              controller: _communityCtrl,
                              label: '组名 (community)',
                              validator: (String? v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? '请输入组名'
                                      : null,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _buildField(
                              controller: _keyCtrl,
                              label: '加密密钥 (-k)',
                              obscureText: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const _SectionTitle('虚拟网络'),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _buildField(
                              controller: _ipv4Ctrl,
                              label: '虚拟 IPv4',
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _buildField(
                              controller: _netmaskCtrl,
                              label: '子网掩码',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _buildField(
                              controller: _gw4Ctrl,
                              label: '默认 IPv4 网关',
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _buildField(
                              controller: _dnsCtrl,
                              label: 'DNS 服务器（可选）',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Expanded(
                            flex: 2,
                            child: _buildField(
                              controller: _macCtrl,
                              label: '固定 MAC',
                              suffixIcon: IconButton(
                                tooltip: '随机生成 MAC',
                                icon: const Icon(Icons.casino_outlined, size: 18),
                                onPressed: () {
                                  _macCtrl.text = generateRandomMac();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _buildField(
                              controller: _mtuCtrl,
                              label: 'MTU',
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _buildField(
                              controller: _portCtrl,
                              label: '本地端口 (0 为随机)',
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              value: _traceLevel,
                              isExpanded: true,
                              decoration: _inputDecoration('日志等级'),
                              items: kTraceLevelOptions
                                  .map(
                                    (TraceLevelOption opt) =>
                                        DropdownMenuItem<int>(
                                      value: opt.value,
                                      child: Text(opt.label),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (int? v) {
                                if (v != null) {
                                  setState(() => _traceLevel = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      _SectionTitle(isV2 ? 'v2 专有参数' : 'v26 专有参数'),
                      const SizedBox(height: 12),
                      if (!isV2) ...<Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: _buildField(
                                controller: _ipv6Ctrl,
                                label: '虚拟 IPv6（如 fd00::10/64）',
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: _buildField(
                                controller: _gw6Ctrl,
                                label: '默认 IPv6 网关',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                value: _ipFamily,
                                isExpanded: true,
                                decoration: _inputDecoration('外层 IP 族'),
                                items: const <DropdownMenuItem<int>>[
                                  DropdownMenuItem<int>(
                                    value: 0,
                                    child: Text('自动双栈'),
                                  ),
                                  DropdownMenuItem<int>(
                                    value: 4,
                                    child: Text('仅 IPv4 (-4)'),
                                  ),
                                  DropdownMenuItem<int>(
                                    value: 6,
                                    child: Text('仅 IPv6 (-6)'),
                                  ),
                                ],
                                onChanged: (int? v) {
                                  if (v != null) {
                                    setState(() => _ipFamily = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                value: _relayStance,
                                isExpanded: true,
                                decoration: _inputDecoration('中继姿态 (-Z)'),
                                items: kRelayStanceOptions
                                    .map(
                                      (RelayStanceOption opt) =>
                                          DropdownMenuItem<int>(
                                        value: opt.value,
                                        child: Text(opt.label),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (int? v) {
                                  if (v != null) {
                                    setState(() => _relayStance = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildField(
                          controller: _tokenCtrl,
                          label: '认证令牌 (-T，最长 32 位 ASCII)',
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('WebSocket 中继模式 (-w)'),
                          value: _enableWebSocket,
                          onChanged: (bool v) =>
                              setState(() => _enableWebSocket = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('游戏模式主动探测 (-G)'),
                          value: _enableGamingMode,
                          onChanged: (bool v) =>
                              setState(() => _enableGamingMode = v),
                        ),
                      ] else ...<Widget>[
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('报头加密 (-H)'),
                          value: _headerEncryption,
                          onChanged: (bool v) =>
                              setState(() => _headerEncryption = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('LZO 压缩 (-z1)'),
                          value: _enableCompress,
                          onChanged: (bool v) =>
                              setState(() => _enableCompress = v),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const _SectionTitle('路由与高级'),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('启用包转发路由 (-r)'),
                        value: _enableRouting,
                        onChanged: (bool v) =>
                            setState(() => _enableRouting = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('启用组播 (-E)'),
                        value: _enableMulticast,
                        onChanged: (bool v) =>
                            setState(() => _enableMulticast = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('接管默认路由（全局代理）'),
                        value: _enableDefaultRoute,
                        onChanged: (bool v) =>
                            setState(() => _enableDefaultRoute = v),
                      ),
                      const SizedBox(height: 10),
                      _buildField(
                        controller: _routesCtrl,
                        label: '自定义路由（每行 CIDR 或 CIDR via 网关）',
                        maxLines: 3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            // 底部固定操作栏
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _save,
                    child: const Text('保存'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, {Widget? suffixIcon}) {
    return InputDecoration(
      labelText: label,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    bool obscureText = false,
    TextInputType? keyboardType,
    int maxLines = 1,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
      decoration: _inputDecoration(label, suffixIcon: suffixIcon),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.primaryBlue,
      ),
    );
  }
}
