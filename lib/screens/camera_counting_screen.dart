// lib/screens/camera_counting_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/camera_ai_service.dart';
import '../services/gatepass_service.dart';
import '../models/camera_ai_models.dart';
import '../utils/communication_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class CameraCountingScreen extends StatefulWidget {
  final CameraAIService cameraService;
  final GatepassService gatepassService;
  final int userId;

  const CameraCountingScreen({
    super.key,
    required this.cameraService,
    required this.gatepassService,
    this.userId = 1,
  });

  @override
  State<CameraCountingScreen> createState() => _CameraCountingScreenState();
}

class _CameraCountingScreenState extends State<CameraCountingScreen> {
  List<CameraDevice> _cameras = [];
  List<CountingSession> _sessions = [];
  CameraDevice? _selectedCamera;
  CountingSession? _activeSession;
  StreamSubscription<int>? _countSubscription;
  bool _loading = true;
  String _sessionType = 'LOADING';
  String? _referenceType;
  int? _referenceId;
  int? _expectedCount;
  int _currentCount = 0;

  Future<void> _addWifiCameraDialog() async {
    final ipC = TextEditingController();
    final nameC = TextEditingController(text: 'WiFi Camera');
    final rtspC = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c)=>AlertDialog(
      title: const Text('Add Wi‑Fi / IP camera'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameC, decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(Icons.videocam_outlined, size: 19))),
        TextField(controller: ipC, decoration: const InputDecoration(labelText: 'Camera IP / host', prefixIcon: Icon(Icons.lan_outlined, size: 19))),
        TextField(controller: rtspC, decoration: const InputDecoration(labelText: 'RTSP URL (optional)', prefixIcon: Icon(Icons.link_rounded, size: 19))),
        const SizedBox(height: 8),
        const Text('Tip: for RTSP use rtsp://ip:554/stream. HTTP snapshot URLs also work.', style: TextStyle(fontSize: 12)),
      ]),
      actions: [TextButton(onPressed: ()=>Navigator.pop(c,false), child: const Text('Cancel')), ElevatedButton(onPressed: ()=>Navigator.pop(c,true), child: const Text('Save'))],
    ));
    if (ok != true) return;
    final ip = ipC.text.trim();
    final rtsp = rtspC.text.trim().isNotEmpty ? rtspC.text.trim() : (ip.isNotEmpty ? 'rtsp://$ip:554/stream1' : null);
    final cam = CameraDevice(
      name: nameC.text.trim().isEmpty ? 'WiFi Camera' : nameC.text.trim(),
      code: 'CAM-${DateTime.now().millisecondsSinceEpoch}',
      deviceType: 'FIXED',
      ipAddress: ip.isEmpty ? null : ip,
      port: 554,
      rtspUrl: rtsp,
      isActive: 1,
    );
    await widget.cameraService.createCamera(cam);
    await _loadCameras();
  }

  Future<void> _openCameraStream() async {
    final cam = _selectedCamera;
    final url = cam?.rtspUrl ?? (cam?.ipAddress != null ? 'http://${cam!.ipAddress}' : null);
    if (url == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No camera IP/RTSP configured.')));
      return;
    }
    await CommunicationHelper.openUrl(url);
  }

  @override
  void initState() {
    super.initState();
    _loadCameras();
    _loadSessions();
  }

  @override
  void dispose() {
    _countSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadCameras() async {
    final cameras = await widget.cameraService.getCameras();
    setState(() => _cameras = cameras);
  }

  Future<void> _loadSessions() async {
    final sessions = await widget.cameraService.getCountingSessions();
    setState(() {
      _sessions = sessions;
      _loading = false;
    });
  }

  Future<void> _startSession() async {
    if (_selectedCamera == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a camera')),
      );
      return;
    }

    final session = await widget.cameraService.startCountingSession(
      camera: _selectedCamera!,
      sessionType: _sessionType,
      referenceType: _referenceType,
      referenceId: _referenceId,
      expectedCount: _expectedCount,
      operatorId: widget.userId,
    );

    setState(() {
      _activeSession = session;
      _currentCount = 0;
    });

    _subscribeToCountStream(session.id!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Started session: ${session.sessionNumber}')),
    );
  }

  void _subscribeToCountStream(int sessionId) {
    _countSubscription?.cancel();
    _countSubscription = widget.cameraService.getCountStream(sessionId).listen(
      (count) {
        setState(() => _currentCount = count);
      },
      onError: (error) {
        debugPrint('Count stream error: $error');
      },
    );
  }

  Future<void> _completeSession() async {
    if (_activeSession == null) return;

    final verifiedCount = await _showVerificationDialog();
    if (verifiedCount != null) {
      await widget.cameraService.completeCountingSession(
        _activeSession!.id!,
        verifiedCount: verifiedCount,
        verifiedBy: 1, // Current user ID
      );
      setState(() => _activeSession = null);
      _countSubscription?.cancel();
      _loadSessions();
    }
  }

  Future<int?> _showVerificationDialog() async {
    final controller = TextEditingController(text: _currentCount.toString());
    return showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Verify Count'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('AI Count: $_currentCount'),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Verified Count'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, int.tryParse(controller.text)),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadSessionStats(int sessionId) async {
    final stats = await widget.cameraService.getSessionStats(sessionId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Session stats: $stats')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        toolbarHeight: 66,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('AI Camera Counting', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('Start counting sessions and verify AI counts', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted.withValues(alpha: 0.95))),
          ],
        ),
        actions: [
          IconButton(tooltip: 'Add Wi‑Fi camera', icon: const Icon(Icons.add_a_photo_outlined, size: 21), onPressed: _addWifiCameraDialog),
          IconButton(tooltip: 'Open stream/URL', icon: const Icon(Icons.wifi_rounded, size: 21), onPressed: _openCameraStream),
          IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded, size: 21), onPressed: () { _loadCameras(); _loadSessions(); }),
        ],
      ),
      body: AppBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Camera Selection & Session Config
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: SurfaceCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader('New counting session', subtitle: 'Pick a camera, set the reference and start counting'),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<CameraDevice>(
                            value: _selectedCamera,
                            decoration: const InputDecoration(labelText: 'Camera', prefixIcon: Icon(Icons.videocam_outlined, size: 19)),
                            items: _cameras.map((c) => DropdownMenuItem(
                              value: c,
                              child: Text('${c.name} (${c.code})', overflow: TextOverflow.ellipsis),
                            )).toList(),
                            onChanged: (v) => setState(() => _selectedCamera = v),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: _sessionType,
                            decoration: const InputDecoration(labelText: 'Session Type', prefixIcon: Icon(Icons.category_outlined, size: 19)),
                            items: ['LOADING', 'UNLOADING', 'TRANSFER', 'CYCLE_COUNT']
                                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                .toList(),
                            onChanged: (v) => setState(() => _sessionType = v!),
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, c) {
                              final narrow = c.maxWidth < 480;
                              final refType = DropdownButtonFormField<String>(
                                value: _referenceType,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'Reference Type', prefixIcon: Icon(Icons.confirmation_number_outlined, size: 19)),
                                items: ['GATEPASS', 'SHIPMENT', 'RECEIVING', 'INVENTORY_CHECK']
                                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                    .toList(),
                                onChanged: (v) => setState(() => _referenceType = v),
                              );
                              final refId = TextFormField(
                                decoration: const InputDecoration(labelText: 'Reference ID', prefixIcon: Icon(Icons.tag_outlined, size: 19)),
                                keyboardType: TextInputType.number,
                                onChanged: (v) => _referenceId = int.tryParse(v),
                              );
                              if (narrow) {
                                return Column(
                                  children: [
                                    refType,
                                    const SizedBox(height: 12),
                                    refId,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: refType),
                                  const SizedBox(width: 12),
                                  Expanded(child: refId),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            decoration: const InputDecoration(labelText: 'Expected Count (optional)', prefixIcon: Icon(Icons.numbers_rounded, size: 19)),
                            keyboardType: TextInputType.number,
                            onChanged: (v) => _expectedCount = int.tryParse(v),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: 280,
                            child: PrimaryButton(
                              label: 'Start Counting Session',
                              icon: Icons.play_arrow_rounded,
                              height: 48,
                              onPressed: _activeSession == null ? _startSession : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Active Session Display
                  if (_activeSession != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: SurfaceCard(
                        gradient: AppGradients.soft(AppColors.teal),
                        border: Border.all(color: AppColors.teal.withValues(alpha: 0.25)),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Active session', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted, letterSpacing: 0.3)),
                                      const SizedBox(height: 2),
                                      Text(
                                        _activeSession!.sessionNumber,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 6,
                                        children: [
                                          _inlineMeta(Icons.category_outlined, _activeSession!.sessionType),
                                          _inlineMeta(Icons.videocam_outlined, _selectedCamera?.name ?? 'N/A'),
                                          if (_activeSession!.expectedCount != null)
                                            _inlineMeta(Icons.flag_outlined, 'Expected ${_activeSession!.expectedCount}'),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '$_currentCount',
                                      style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w800, color: AppColors.teal, height: 1.05, letterSpacing: -1),
                                    ),
                                    const Text('AI count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted)),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: _completeSession,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.amber,
                                      minimumSize: const Size(0, 46),
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                    ),
                                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                                    label: const Text('Complete & Verify', maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _activeSession = null;
                                        _countSubscription?.cancel();
                                      });
                                    },
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                    ),
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    label: const Text('Cancel Session', maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  // Session History
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(20, 18, 16, 8),
                          child: SectionHeader('Recent sessions', subtitle: 'Tap a session to load its statistics'),
                        ),
                        Expanded(
                          child: _sessions.isEmpty
                              ? const EmptyState(
                                  icon: Icons.center_focus_strong_rounded,
                                  title: 'No counting sessions yet',
                                  message: 'Start a counting session above to see AI-verified counts and discrepancies here.',
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                  itemCount: _sessions.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (context, index) => _sessionCard(_sessions[index]),
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _sessionCard(CountingSession s) {
    final color = _getStatusColor(s.status);
    return SurfaceCard(
      onTap: () => _loadSessionStats(s.id!),
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconTile(_getSessionIcon(s.sessionType), color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.sessionNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(s.status, color, compact: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${s.sessionType}  •  ${DateFormat('MMM dd, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(s.startTime ?? 0))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _inlineMeta(Icons.psychology_outlined, 'AI ${s.aiCount}'),
                    _inlineMeta(Icons.verified_outlined, 'Verified ${s.verifiedCount ?? 'N/A'}'),
                    _inlineMeta(Icons.compare_arrows, 'Discrepancy ${s.discrepancy}'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _inlineMeta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.muted),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.slate)),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'VERIFIED': return AppColors.success;
      case 'COMPLETED': return AppColors.cyan;
      case 'DISPUTED': return AppColors.amber;
      case 'IN_PROGRESS': return AppColors.violet;
      default: return AppColors.muted;
    }
  }

  IconData _getSessionIcon(String type) {
    switch (type) {
      case 'LOADING': return Icons.upload_rounded;
      case 'UNLOADING': return Icons.download_rounded;
      case 'TRANSFER': return Icons.swap_horiz_rounded;
      default: return Icons.inventory_rounded;
    }
  }
}

class CameraCalibrationScreen extends StatefulWidget {
  final CameraAIService cameraService;

  const CameraCalibrationScreen({super.key, required this.cameraService});

  @override
  State<CameraCalibrationScreen> createState() => _CameraCalibrationScreenState();
}

class _CameraCalibrationScreenState extends State<CameraCalibrationScreen> {
  List<CameraDevice> _cameras = [];
  CameraDevice? _selectedCamera;
  List<CameraCalibration> _calibrations = [];
  String _calibrationType = 'COUNT_LINE';
  String _referenceObject = '';
  double _referenceSize = 0;
  double _pixelMeasurement = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadCameras();
  }

  Future<void> _loadCameras() async {
    final cameras = await widget.cameraService.getCameras();
    setState(() {
      _cameras = cameras;
      _loading = false;
    });
  }

  Future<void> _loadCalibrations() async {
    if (_selectedCamera == null) return;
    final cals = await widget.cameraService.getCalibrations(_selectedCamera!.id!);
    setState(() => _calibrations = cals);
  }

  Future<void> _saveCalibration() async {
    if (_selectedCamera == null) return;

    final factor = _referenceSize / _pixelMeasurement;

    await widget.cameraService.createCalibration(CameraCalibration(
      cameraId: _selectedCamera!.id!,
      calibrationType: _calibrationType,
      referenceObject: _referenceObject,
      referenceSize: _referenceSize,
      pixelMeasurement: _pixelMeasurement,
      calibrationFactor: factor,
      accuracyPercent: 95.0, // Would calculate from multiple measurements
      calibratedBy: 1,
    ));

    _loadCalibrations();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Calibration saved. Factor: ${factor.toStringAsFixed(4)}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        toolbarHeight: 66,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Camera Calibration', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('Map pixel measurements to real-world references', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted.withValues(alpha: 0.95))),
          ],
        ),
      ),
      body: AppBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionHeader('Select camera', subtitle: 'Calibrations are stored per camera'),
                        const SizedBox(height: 12),
                        SurfaceCard(
                          padding: const EdgeInsets.all(16),
                          child: DropdownButtonFormField<CameraDevice>(
                            value: _selectedCamera,
                            decoration: const InputDecoration(labelText: 'Select Camera', prefixIcon: Icon(Icons.videocam_outlined, size: 19)),
                            items: _cameras.map((c) => DropdownMenuItem(
                              value: c,
                              child: Text('${c.name} (${c.code})', overflow: TextOverflow.ellipsis),
                            )).toList(),
                            onChanged: (v) {
                              setState(() {
                                _selectedCamera = v;
                                _loadCalibrations();
                              });
                            },
                          ),
                        ),
                        if (_selectedCamera != null) ...[
                          const SizedBox(height: 16),
                          const SectionHeader('New calibration', subtitle: 'Reference object size vs. measured pixels'),
                          const SizedBox(height: 12),
                          SurfaceCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DropdownButtonFormField<String>(
                                  value: _calibrationType,
                                  decoration: const InputDecoration(labelText: 'Calibration Type', prefixIcon: Icon(Icons.tune_rounded, size: 19)),
                                  items: ['DISTANCE', 'COUNT_LINE', 'ROI', 'LENS']
                                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                      .toList(),
                                  onChanged: (v) => setState(() => _calibrationType = v!),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  decoration: const InputDecoration(labelText: 'Reference Object (e.g., Standard Box, Pallet)', prefixIcon: Icon(Icons.inventory_2_outlined, size: 19)),
                                  onChanged: (v) => _referenceObject = v,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        decoration: const InputDecoration(labelText: 'Reference Size (meters)', prefixIcon: Icon(Icons.straighten_rounded, size: 19)),
                                        keyboardType: TextInputType.number,
                                        onChanged: (v) => _referenceSize = double.tryParse(v) ?? 0,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: TextFormField(
                                        decoration: const InputDecoration(labelText: 'Pixel Measurement', prefixIcon: Icon(Icons.crop_free_rounded, size: 19)),
                                        keyboardType: TextInputType.number,
                                        onChanged: (v) => _pixelMeasurement = double.tryParse(v) ?? 0,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                SizedBox(
                                  width: 230,
                                  child: PrimaryButton(
                                    label: 'Save Calibration',
                                    icon: Icons.save_rounded,
                                    height: 48,
                                    onPressed: _referenceSize > 0 && _pixelMeasurement > 0 ? _saveCalibration : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          SectionHeader('Saved calibrations', subtitle: '${_calibrations.length} saved for this camera'),
                          const SizedBox(height: 10),
                          if (_calibrations.isEmpty)
                            const EmptyState(
                              icon: Icons.straighten_rounded,
                              title: 'No calibrations yet',
                              message: 'Save a calibration to map pixel measurements to real-world sizes for this camera.',
                            )
                          else
                            ..._calibrations.map((c) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: SurfaceCard(
                                    padding: const EdgeInsets.all(13),
                                    radius: 18,
                                    child: Row(
                                      children: [
                                        const AppIconTile(Icons.straighten_rounded, AppColors.cyan, size: 42),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${c.calibrationType} - ${c.referenceObject}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Factor ${c.calibrationFactor?.toStringAsFixed(4)}  •  Accuracy ${c.accuracyPercent?.toStringAsFixed(1)}%',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          DateFormat('MMM dd, yyyy').format(DateTime.fromMillisecondsSinceEpoch(c.calibratedAt ?? 0)),
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                )),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}