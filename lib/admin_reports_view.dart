import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'quote_feed.dart';
import 'user_report.dart';

/// 관리자 화면의 "사용자 신고" 탭. 미처리 신고를 대상 사용자별로 묶어 보여 준다.
///
/// 닉네임 초기화와 사진 삭제는 신고를 닫지 않으므로 둘 다 한 뒤 "처리 완료"를 누를 수 있다.
class AdminReportsView extends StatefulWidget {
  const AdminReportsView({super.key, required this.onError});

  /// 세션 만료 처리까지 포함한 관리자 화면 공용 오류 처리
  final void Function(String label, Object error) onError;

  @override
  State<AdminReportsView> createState() => _AdminReportsViewState();
}

class _AdminReportsViewState extends State<AdminReportsView> {
  List<Map<String, dynamic>> _reports = [];
  bool _isLoading = true;
  bool _isWorking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final response = await Supabase.instance.client.rpc(
        'admin_get_user_reports',
      );
      if (!mounted) return;
      setState(() {
        _reports = List<Map<String, dynamic>>.from(response as List);
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      widget.onError('신고 목록 로드 실패', error);
    }
  }

  Future<void> _run(String label, Future<void> Function() action) async {
    if (_isWorking) return;
    setState(() => _isWorking = true);
    try {
      await action();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$label 완료')));
    } catch (error) {
      if (mounted) widget.onError('$label 실패', error);
    } finally {
      if (mounted) setState(() => _isWorking = false);
    }
  }

  Future<void> _call(String function, String publicId) async {
    final changed = await Supabase.instance.client.rpc(
      function,
      params: {'p_public_id': publicId},
    );
    if (changed != true) throw Exception('이미 처리되었거나 없는 사용자입니다.');
    QuoteFeed.clear(); // 초기화한 닉네임이 신청 명언 배지에 남지 않게 한다.
  }

  /// 공개 URL로 계속 열리지 않도록 파일을 먼저 지우고 연결을 끊는다.
  Future<void> _removeImage(String publicId, String imageUrl) async {
    final segments = Uri.parse(imageUrl).pathSegments;
    final bucketIndex = segments.indexOf('avatars');
    if (bucketIndex >= 0) {
      await Supabase.instance.client.storage.from('avatars').remove([
        segments.sublist(bucketIndex + 1).join('/'),
      ]);
    }
    await _call('admin_remove_profile_image', publicId);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _load,
      child: _reports.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 160),
                Icon(Icons.check_circle_outline, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text(
                  '처리할 신고가 없습니다',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 16),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _reports.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, index) => _buildCard(_reports[index]),
            ),
    );
  }

  Widget _buildCard(Map<String, dynamic> report) {
    final publicId = report['public_id'].toString();
    final nickname = report['nickname']?.toString() ?? '';
    final imageUrl = report['profile_image_url']?.toString() ?? '';
    final reasons = [
      for (final code in report['reasons'] as List? ?? const [])
        UserReportReason.labelOf(code.toString()),
    ];
    // 신고 뒤에 닉네임을 바꿨으면 신고 당시 닉네임도 함께 보여 준다.
    final previousNicknames = [
      for (final name in report['reported_nicknames'] as List? ?? const [])
        if (name.toString() != nickname) name.toString(),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipOval(
                child: imageUrl.isEmpty
                    ? const _EmptyProfile()
                    : Image.network(
                        imageUrl,
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const _EmptyProfile(),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nickname,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (previousNicknames.isNotEmpty)
                      Text(
                        '신고 당시: ${previousNicknames.join(', ')}',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      '신고 ${report['report_count']}건 · ${reasons.join(', ')}',
                      style: const TextStyle(fontSize: 13, color: Colors.red),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _isWorking
                    ? null
                    : () => _run(
                        '닉네임 초기화',
                        () => _call('admin_reset_nickname', publicId),
                      ),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('닉네임 초기화'),
              ),
              OutlinedButton(
                onPressed: _isWorking || imageUrl.isEmpty
                    ? null
                    : () =>
                          _run('사진 삭제', () => _removeImage(publicId, imageUrl)),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('사진 삭제'),
              ),
              ElevatedButton(
                onPressed: _isWorking
                    ? null
                    : () => _run(
                        '신고 처리',
                        () => _call('admin_resolve_user_reports', publicId),
                      ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF81A684),
                  foregroundColor: Colors.white,
                ),
                child: const Text('처리 완료'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyProfile extends StatelessWidget {
  const _EmptyProfile();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 72,
      color: const Color(0xFFE4E4E4),
      child: const Icon(Icons.person_outline, size: 40),
    );
  }
}
