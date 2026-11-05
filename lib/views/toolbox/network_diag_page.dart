import '../common/responsive_center.dart';
import 'widgets/network_diag_view.dart';
import 'package:flutter/material.dart';

class NetworkDiagPage extends StatelessWidget {
  const NetworkDiagPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('本机网络检查'),
      ),
      body: const ResponsiveCenter(
        child: NetworkDiagView(),
      ),
    );
  }
}
