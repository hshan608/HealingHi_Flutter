import 'package:flutter/material.dart';
import 'admin_auth.dart';
import 'admin_reports_view.dart';
import 'quote_feed.dart';
import 'typographic_quotes.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _passwordObscured = true;
  bool _isLoggedIn = AdminAuth.hasSession;
  bool _isLoggingIn = false;
  String? _loginError;

  List<Map<String, dynamic>> _pendingQuotes = [];
  Map<String, String> _applicantNames = {}; // device_id -> user_id
  Map<String, String?> _quoteImageUrls = {}; // request_quote id -> image_url
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (_isLoggedIn) {
      _loadPendingQuotes();
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadPendingQuotes() async {
    setState(() => _isLoading = true);
    try {
      final response = await supabase.rpc('admin_get_pending_quotes');
      final quotes = List<Map<String, dynamic>>.from(response as List);
      final nameMap = <String, String>{};
      final imageMap = <String, String?>{};
      for (final quote in quotes) {
        final deviceId = quote['device_id']?.toString();
        final applicantName = quote['applicant_name']?.toString();
        if (deviceId != null && applicantName != null) {
          nameMap[deviceId] = applicantName;
        }
        final quoteId = quote['id']?.toString();
        if (quoteId != null) {
          imageMap[quoteId] = quote['image_url']?.toString();
        }
      }

      if (mounted) {
        setState(() {
          _pendingQuotes = quotes;
          _applicantNames = nameMap;
          _quoteImageUrls = imageMap;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _handleRequestError('로드 실패', e);
      }
    }
  }

  Future<void> _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (_isLoggingIn) return;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _loginError = '이메일과 비밀번호를 입력해 주세요');
      return;
    }

    setState(() {
      _isLoggingIn = true;
      _loginError = null;
    });
    final result = await AdminAuth.login(email, password);
    if (!mounted) return;

    final succeeded = result == AdminLoginResult.success;
    setState(() {
      _isLoggingIn = false;
      _isLoggedIn = succeeded;
      _loginError = succeeded ? null : result.message;
    });
    if (succeeded) {
      _passwordController.clear();
      await _loadPendingQuotes();
    }
  }

  Future<void> _logout({String? message}) async {
    setState(() {
      _isLoggedIn = false;
      _loginError = message;
      _pendingQuotes = [];
      _applicantNames = {};
      _quoteImageUrls = {};
    });
    await AdminAuth.logout();
  }

  /// 세션 만료나 권한 해제면 로그인 화면으로 돌려보내고, 그 외 오류는 안내만 한다.
  void _handleRequestError(String label, Object error) {
    if (AdminAuth.requiresLogin(error)) {
      _logout(message: '로그인이 만료되었거나 관리자 권한이 없습니다');
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label: $error'), backgroundColor: Colors.red),
    );
  }

  Future<void> _approveQuote(Map<String, dynamic> quote) async {
    final rowId = quote['id'].toString();

    try {
      final approved = await supabase.rpc(
        'admin_approve_quote',
        params: {'p_request_id': int.parse(rowId)},
      );
      if (approved != true) throw Exception('이미 처리되었거나 존재하지 않는 신청입니다.');
      QuoteFeed.clear(); // 방금 게시한 명언이 홈과 검색에 바로 보이게 한다.

      if (mounted) {
        setState(() {
          _pendingQuotes.removeWhere((q) => q['id'].toString() == rowId);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('승인되었습니다'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        _handleRequestError('승인 실패', e);
      }
    }
  }

  Future<void> _rejectQuote(Map<String, dynamic> quote) async {
    final rowId = quote['id'].toString();

    try {
      final rejected = await supabase.rpc(
        'admin_reject_quote',
        params: {'p_request_id': int.parse(rowId)},
      );
      if (rejected != true) throw Exception('이미 처리되었거나 존재하지 않는 신청입니다.');

      if (mounted) {
        setState(() {
          _pendingQuotes.removeWhere((q) => q['id'].toString() == rowId);
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('거절되었습니다')));
      }
    } catch (e) {
      if (mounted) {
        _handleRequestError('거절 실패', e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF5F5F5),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.black87),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            _isLoggedIn ? '관리자' : '관리자 로그인',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          actions: [
            if (_isLoggedIn)
              IconButton(
                icon: const Icon(Icons.logout, color: Colors.black87),
                tooltip: '로그아웃',
                onPressed: _logout,
              ),
          ],
          bottom: _isLoggedIn
              ? const TabBar(
                  labelColor: Color(0xFF81A684),
                  indicatorColor: Color(0xFF81A684),
                  tabs: [
                    Tab(text: '명언 신청'),
                    Tab(text: '사용자 신고'),
                  ],
                )
              : null,
        ),
        body: _isLoggedIn
            ? TabBarView(
                children: [
                  _buildAdminList(),
                  AdminReportsView(onError: _handleRequestError),
                ],
              )
            : _buildLoginForm(),
      ),
    );
  }

  InputDecoration _loginInputDecoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _buildLoginForm() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32.0),
        child: AutofillGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 64, color: Colors.grey),
              const SizedBox(height: 24),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.username],
                decoration: _loginInputDecoration('관리자 이메일'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: _passwordObscured,
                autofillHints: const [AutofillHints.password],
                decoration: _loginInputDecoration('비밀번호').copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      _passwordObscured
                          ? Icons.visibility_off
                          : Icons.visibility,
                    ),
                    onPressed: () {
                      setState(() {
                        _passwordObscured = !_passwordObscured;
                      });
                    },
                  ),
                ),
                onSubmitted: (_) => _login(),
              ),
              if (_loginError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _loginError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoggingIn ? null : _login,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF81A684),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: Text(
                    _isLoggingIn ? '로그인 중' : '로그인',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdminList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pendingQuotes.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              '대기 중인 신청이 없습니다',
              style: TextStyle(color: Colors.grey, fontSize: 16),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadPendingQuotes,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _pendingQuotes.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          return _buildQuoteCard(_pendingQuotes[index]);
        },
      ),
    );
  }

  Widget _buildQuoteCard(Map<String, dynamic> quote) {
    final rowId = quote['id'].toString();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF81A684).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  quote['tag_kr'] ?? '',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF81A684),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'ID: $rowId',
                style: TextStyle(fontSize: 11, color: Colors.grey[400]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            toTypographicQuotes(quote['text_kr']?.toString() ?? ''),
            style: const TextStyle(
              fontSize: 15,
              color: Colors.black87,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '- ${quote['resoner_kr'] ?? ''}',
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey[600],
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '신청자: ${_applicantNames[quote['device_id']?.toString()] ?? quote['device_id'] ?? '알 수 없음'}',
            style: TextStyle(fontSize: 11, color: Colors.grey[400]),
          ),
          if (_quoteImageUrls[rowId] != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                _quoteImageUrls[rowId]!,
                width: double.infinity,
                height: 200,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        height: 200,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                errorBuilder: (_, __, ___) => Text(
                  '이미지를 불러올 수 없습니다',
                  style: TextStyle(color: Colors.grey[500], fontSize: 12),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _rejectQuote(quote),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('거절'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _approveQuote(quote),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF81A684),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('승인'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
