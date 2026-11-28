import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const WeightAuditApp());

class WeightAuditApp extends StatelessWidget {
  const WeightAuditApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Weight Audit',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const WeightListPage(),
    );
  }
}

/// 表示・コピー用の項目定義（キー, ラベル）
const fields = <(String, String)>[
  ('timeLocal', '測定日時 (ローカル)'),
  ('timeUtc', '測定日時 (UTC)'),
  ('zoneOffset', 'UTCオフセット'),
  ('weightKg', '体重 (kg)'),
  ('lastModifiedLocal', '書き込み/更新日時 (ローカル)'),
  ('lastModifiedUtc', '書き込み/更新日時 (UTC)'),
  ('dataOrigin', '書き込み元アプリ'),
  ('recordingMethod', '記録方式'),
  ('deviceType', 'デバイス種別'),
  ('manufacturer', 'メーカー'),
  ('model', 'モデル'),
  ('clientRecordId', 'clientRecordId'),
  ('clientRecordVersion', 'clientRecordVersion'),
  ('id', 'レコードID'),
];

String fmt(dynamic v) {
  if (v == null) return '';
  if (v is double) return v.toStringAsFixed(2);
  return v.toString();
}

String detailText(Map r) =>
    fields.map((f) => '${f.$2}: ${fmt(r[f.$1])}').join('\n');

String tsv(List<Map> rows) {
  final header = fields.map((f) => f.$2).join('\t');
  final body = rows.map((r) => fields.map((f) => fmt(r[f.$1])).join('\t'));
  return [header, ...body].join('\n');
}

class WeightListPage extends StatefulWidget {
  const WeightListPage({super.key});

  @override
  State<WeightListPage> createState() => _WeightListPageState();
}

class _WeightListPageState extends State<WeightListPage> {
  static const _ch = MethodChannel('weight_audit/health');

  String _status = '確認中…';
  bool _loading = false;
  bool _hasWeight = false;
  bool _hasHistory = false;
  int? _days = 30; // null = 全期間
  List<Map> _rows = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final sdk = await _ch.invokeMethod<String>('sdkStatus');
    if (sdk != 'AVAILABLE') {
      setState(() => _status = sdk == 'UPDATE_REQUIRED'
          ? 'Health Connect の更新が必要です'
          : 'Health Connect が利用できません');
      return;
    }
    await _checkPermissions();
    if (_hasWeight) await _load();
  }

  Future<void> _checkPermissions() async {
    final p = await _ch.invokeMapMethod<String, bool>('grantedPermissions');
    setState(() {
      _hasWeight = p?['weight'] ?? false;
      _hasHistory = p?['history'] ?? false;
      _status = _hasWeight ? '権限OK' : '体重の読み取り権限がありません';
    });
  }

  Future<void> _request() async {
    try {
      final p = await _ch.invokeMapMethod<String, bool>('requestPermissions');
      setState(() {
        _hasWeight = p?['weight'] ?? false;
        _hasHistory = p?['history'] ?? false;
      });
      if (_hasWeight) await _load();
    } on PlatformException catch (e) {
      _snack('権限リクエスト失敗: ${e.message}');
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await _ch.invokeListMethod<Map>('readWeights', {'days': _days});
      setState(() {
        _rows = list ?? [];
        _status = '${_rows.length} 件';
      });
    } on PlatformException catch (e) {
      setState(() => _status = 'エラー: ${e.code} ${e.message ?? ''}');
    } finally {
      setState(() => _loading = false);
    }
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    _snack('$label をコピーしました');
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  void _showDetail(Map r) {
    final text = detailText(r);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: SelectableText(text,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('詳細をすべてコピー'),
                onPressed: () {
                  Navigator.pop(context);
                  _copy(text, '詳細');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Health Connect 体重ログ'),
        actions: [
          IconButton(
            tooltip: '全件をTSVでコピー（スプレッドシートに貼り付け可）',
            icon: const Icon(Icons.copy_all),
            onPressed: _rows.isEmpty ? null : () => _copy(tsv(_rows), '全 ${_rows.length} 件'),
          ),
          IconButton(
            tooltip: '再読み込み',
            icon: const Icon(Icons.refresh),
            onPressed: _hasWeight && !_loading ? _load : null,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(child: Text(_status)),
                DropdownButton<int?>(
                  value: _days,
                  items: const [
                    DropdownMenuItem(value: 30, child: Text('30日')),
                    DropdownMenuItem(value: 365, child: Text('1年')),
                    DropdownMenuItem(value: null, child: Text('全期間')),
                  ],
                  onChanged: (v) {
                    setState(() => _days = v);
                    if (_hasWeight) _load();
                  },
                ),
              ],
            ),
          ),
          if (!_hasWeight)
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(onPressed: _request, child: const Text('権限を許可する')),
            ),
          if (_hasWeight && !_hasHistory)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '※ 履歴読み取り権限が無いため、権限付与より30日以上前のデータは取得されません',
                style: TextStyle(fontSize: 12, color: Colors.orange),
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: ListView.separated(
              itemCount: _rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final r = _rows[i];
                final manual = r['recordingMethod'] == 'MANUAL_ENTRY';
                return ListTile(
                  leading: Icon(manual ? Icons.edit_note : Icons.monitor_weight,
                      color: manual ? Colors.orange : Colors.teal),
                  title: Text('${fmt(r['weightKg'])} kg   ${fmt(r['timeLocal'])}'),
                  subtitle: Text(
                    '${fmt(r['dataOrigin'])}\n'
                    '${fmt(r['recordingMethod'])} / 更新 ${fmt(r['lastModifiedLocal'])}',
                  ),
                  isThreeLine: true,
                  onTap: () => _showDetail(r),
                  onLongPress: () => _copy(detailText(r), '詳細'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
