import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 앱 안에서 보여 주는 법적 문서.
///
/// 스토어에 등록하는 웹페이지와 내용이 달라지지 않도록 `docs/`의 같은 파일을 쓴다.
enum LegalDocument {
  privacyPolicy('개인정보처리방침', 'docs/privacy-policy.md'),
  termsOfService('이용약관', 'docs/terms-of-service.md');

  const LegalDocument(this.title, this.assetPath);

  final String title;
  final String assetPath;
}

/// `docs/`의 문서를 읽어 보여 주는 화면. 제목(`#`, `##`)과 목록(`-`)만 해석한다.
class LegalPage extends StatefulWidget {
  const LegalPage({super.key, required this.document});

  final LegalDocument document;

  static Future<void> open(BuildContext context, LegalDocument document) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => LegalPage(document: document)),
    );
  }

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  late final Future<String> _content = rootBundle.loadString(
    widget.document.assetPath,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F5F5),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          widget.document.title,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: FutureBuilder<String>(
        future: _content,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('문서를 불러오지 못했어요.'));
          }
          final content = snapshot.data;
          if (content == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return SelectionArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                25,
                8,
                25,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in content.split('\n'))
                    if (line.trim().isNotEmpty && !line.startsWith('# '))
                      _buildLine(line.trim()),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLine(String line) {
    const bodyStyle = TextStyle(
      color: Color(0xFF333333),
      fontSize: 14,
      height: 1.6,
    );

    if (line.startsWith('## ')) {
      return Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 6),
        child: Text(
          line.substring(3),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1.4,
          ),
        ),
      );
    }
    if (line.startsWith('- ')) {
      return Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('•  ', style: bodyStyle),
            Expanded(child: Text(line.substring(2), style: bodyStyle)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Text(line, style: bodyStyle),
    );
  }
}

/// 다른 사용자에게 보이는 내용(닉네임·사진·신청 명언)을 올리기 전에 받는 약관 동의.
class TermsConsent {
  TermsConsent._();

  /// 약관의 금지 항목을 크게 바꾸면 버전을 올려 다시 동의받는다.
  static const String storageKey = 'terms_of_service_accepted_v1';

  /// 이미 동의했으면 바로 `true`. 아니면 팝업을 띄우고 동의 여부를 돌려준다.
  static Future<bool> ensureAccepted(BuildContext context) async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(storageKey) ?? false) return true;
    if (!context.mounted) return false;

    final accepted = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x9F000000),
      builder: (_) => const _TermsConsentDialog(),
    );
    if (accepted != true) return false;
    await preferences.setBool(storageKey, true);
    return true;
  }
}

// 색상·모서리는 공용 안내 팝업(app_popup.dart)과 맞추고, 문구가 길어 높이만 늘어나게 한다.
class _TermsConsentDialog extends StatelessWidget {
  const _TermsConsentDialog();

  static const _rules = [
    '닉네임, 사진, 신청한 명언은 다른 사용자에게 보여요.',
    '욕설, 혐오, 음란물, 사칭은 올릴 수 없어요.',
    '다른 사람의 개인정보나 허락 없이 쓴 사진은 올릴 수 없어요.',
    '약관에 어긋나면 닉네임이나 사진이 삭제될 수 있어요.',
  ];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      elevation: 0,
      backgroundColor: const Color(0xFFF6F4F1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '올리기 전에 확인해 주세요',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              for (final rule in _rules)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('•  ', style: TextStyle(fontSize: 15)),
                      Expanded(
                        child: Text(
                          rule,
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 15,
                            fontWeight: FontWeight.w300,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              TextButton(
                onPressed: () =>
                    LegalPage.open(context, LegalDocument.termsOfService),
                child: const Text(
                  '이용약관 전체 보기',
                  style: TextStyle(
                    color: Color(0xFF757575),
                    fontSize: 14,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text(
                        '동의하고 계속',
                        style: TextStyle(
                          color: Color(0xFF81A684),
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text(
                        '취소',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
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
