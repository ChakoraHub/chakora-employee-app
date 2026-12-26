import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../services/employee_api_service.dart';
import '../../services/login_service.dart';

// ============================================================================
// MODEL
// ============================================================================
// In a real project this would live in lib/models/id_card_model.dart

enum IdCardStatus { valid, expired, pending }

class IdCardModel {
  final String employeeId;
  final String idNumber;
  final String employeeName;
  final String? photoUrl;
  final String? profileImage;
  final String department;
  final String designation;
  final DateTime? issueDate;
  final DateTime? expiryDate;
  final DateTime? joinDate;
  final String employmentStatus;

  const IdCardModel({
    required this.employeeId,
    required this.idNumber,
    required this.employeeName,
    this.photoUrl,
    this.profileImage,
    required this.department,
    required this.designation,
    this.issueDate,
    this.expiryDate,
    this.joinDate,
    required this.employmentStatus,
  });

  IdCardStatus get status {
    if (expiryDate == null) return IdCardStatus.pending;
    final today = DateTime.now();
    final todayDateOnly = DateTime(today.year, today.month, today.day);
    final expiryDateOnly =
        DateTime(expiryDate!.year, expiryDate!.month, expiryDate!.day);
    return expiryDateOnly.isBefore(todayDateOnly)
        ? IdCardStatus.expired
        : IdCardStatus.valid;
  }

  /// Constructs the full network URL for relative or absolute photo paths.
  String? get resolvedPhotoUrl {
    final raw = (photoUrl ?? profileImage)?.trim();
    if (raw == null || raw.isEmpty) return null;

    // Full absolute URL
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }

    // Relative path starting with / (e.g. /static/profile_photo/...)
    const baseUrl = kApiBaseUrl;
    if (raw.startsWith('/')) {
      return '$baseUrl$raw';
    }

    // Relative filename (e.g. defaultpicture.jpg)
    return '$baseUrl/static/$raw';
  }

  factory IdCardModel.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(String? value) {
      if (value == null || value.isEmpty) return null;
      return DateTime.tryParse(value);
    }

    final emp = (json['employee'] is Map)
        ? Map<String, dynamic>.from(json['employee'] as Map)
        : null;

    final photo = emp?['photo_url'] ??
        json['photo_url'] ??
        json['photoUrl'] ??
        json['profileImage'] ??
        emp?['profile_pic'] ??
        json['profile_image'];

    final empId = (emp?['employee_id'] ?? json['employeeId'] ?? json['employee_id'] ?? 'N/A').toString();
    final idNum = (emp?['id_number'] ?? json['idNumber'] ?? json['id_number'] ?? empId).toString();

    return IdCardModel(
      employeeId: empId,
      idNumber: idNum,
      employeeName: (emp?['name'] ?? json['employeeName'] ?? json['employee_name'] ?? '').toString(),
      photoUrl: photo?.toString(),
      profileImage: photo?.toString(),
      department: (emp?['department'] ?? json['department'] ?? 'N/A').toString(),
      designation: (emp?['designation'] ?? json['designation'] ?? 'N/A').toString(),
      issueDate: parseDate((emp?['issue_date'] ?? json['issueDate'] ?? json['issue_date'])?.toString()),
      expiryDate: parseDate((emp?['expiry_date'] ?? json['expiryDate'] ?? json['expiry_date'])?.toString()),
      joinDate: parseDate((emp?['join_date'] ?? json['joinDate'] ?? json['join_date'])?.toString()),
      employmentStatus: (emp?['employment_status'] ??
          json['employmentStatus'] ??
          json['employment_status'] ??
          'N/A').toString(),
    );
  }

  IdCardModel copyWith({
    String? employeeId,
    String? idNumber,
    String? employeeName,
    String? photoUrl,
    String? profileImage,
    String? department,
    String? designation,
    DateTime? issueDate,
    DateTime? expiryDate,
    DateTime? joinDate,
    String? employmentStatus,
  }) {
    final effectivePhoto = photoUrl ?? profileImage ?? this.photoUrl ?? this.profileImage;
    return IdCardModel(
      employeeId: employeeId ?? this.employeeId,
      idNumber: idNumber ?? this.idNumber,
      employeeName: employeeName ?? this.employeeName,
      photoUrl: effectivePhoto,
      profileImage: effectivePhoto,
      department: department ?? this.department,
      designation: designation ?? this.designation,
      issueDate: issueDate ?? this.issueDate,
      expiryDate: expiryDate ?? this.expiryDate,
      joinDate: joinDate ?? this.joinDate,
      employmentStatus: employmentStatus ?? this.employmentStatus,
    );
  }
}

// ============================================================================
// SCREEN
// ============================================================================
// lib/screens/idcard/id_card_screen.dart

class IdCardScreen extends StatefulWidget {
  const IdCardScreen({super.key});

  @override
  State<IdCardScreen> createState() => _IdCardScreenState();
}

class _IdCardScreenState extends State<IdCardScreen> {
  static const Color _primaryBlue = Color(0xFF3498DB);
  static const Color _darkBlue = Color(0xFF2C3E50);
  static const Color _gradientStart = Color(0xFF667EEA);
  static const Color _gradientEnd = Color(0xFF764BA2);

  bool _isLoading = true;
  String? _errorMessage;
  IdCardModel? _idCard;

  @override
  void initState() {
    super.initState();
    _loadIdCard();
  }

  Future<void> _loadIdCard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final json = await EmployeeApiService().getIdCard();
      if (json != null && mounted) {
        setState(() {
          _idCard = IdCardModel.fromJson(json);
          _isLoading = false;
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load ID card. Please try again.';
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load ID card. Please try again.';
        _isLoading = false;
      });
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _handlePrint() {
    // TODO: Wire up screenshot/PDF capture + native print/share.
    _showSnack('ID card sent to print.');
  }

  void _handleShare() {
    // TODO: Wire up native share of the captured ID card image/PDF.
    _showSnack('ID card ready to share.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: _buildAppBar(),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadIdCard,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_errorMessage != null) _buildErrorAlert(),
                      if (_idCard != null) ...[
                        _buildIdCard(_idCard!),
                        const SizedBox(height: 24),
                        _buildIdCardDetails(_idCard!),
                        const SizedBox(height: 24),
                        _buildActionButtons(),
                      ] else if (_errorMessage == null)
                        _buildEmptyState(),
                      const SizedBox(height: 24),
                      _buildBackLink(),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // APP BAR
  // ---------------------------------------------------------------------
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _darkBlue,
      foregroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Employee ID Card',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          if (_idCard != null)
            Text(
              '${_idCard!.employeeName} | ${_idCard!.employeeId}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // ERROR ALERT
  // ---------------------------------------------------------------------
  Widget _buildErrorAlert() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8D7DA),
        border: Border.all(color: const Color(0xFFF5C6CB)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Color(0xFF721C24), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFF721C24)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // MAIN ID CARD
  // ---------------------------------------------------------------------
  Widget _buildIdCard(IdCardModel card) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.badge, color: _darkBlue),
                SizedBox(width: 8),
                Text(
                  'Your ID Card',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _darkBlue,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Center(child: _buildIdCardVisual(card)),
          ],
        ),
      ),
    );
  }

  Widget _buildIdCardVisual(IdCardModel card) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 400),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_gradientStart, _gradientEnd],
        ),
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // decorative circle, matching the ::before pseudo-element
            Positioned(
              top: -80,
              right: -80,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildIdCardHeader(),
                const SizedBox(height: 20),
                _buildIdCardBody(card),
                const SizedBox(height: 20),
                _buildIdCardFooter(card),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIdCardHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'CHAKORA HUB',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.2),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            'EMPLOYEE ID',
            style: TextStyle(fontSize: 11, color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _buildIdCardBody(IdCardModel card) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildEmployeePhoto(card),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                card.employeeName.isNotEmpty ? card.employeeName : 'N/A',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                'ID: ${card.employeeId}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.8),
                ),
              ),
              const SizedBox(height: 8),
              _idCardInfoRow('Department:', card.department),
              _idCardInfoRow('Designation:', card.designation),
              _idCardInfoRow(
                'Issue Date:',
                card.issueDate != null
                    ? DateFormat('dd/MM/yyyy').format(card.issueDate!)
                    : 'N/A',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmployeePhoto(IdCardModel card) {
    final initials = card.employeeName.trim().isNotEmpty
        ? card.employeeName
            .trim()
            .split(' ')
            .where((s) => s.isNotEmpty)
            .map((s) => s[0].toUpperCase())
            .take(2)
            .join()
        : 'CH';

    return GestureDetector(
      onTap: () => _showPhotoOptionsDialog(card),
      child: Tooltip(
        message: 'Tap to view or change profile photo',
        child: Stack(
          children: [
            Container(
              width: 86,
              height: 104,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
                color: Colors.white.withOpacity(0.15),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7.5),
                child: _buildPhotoContent(card, initials),
              ),
            ),
            Positioned(
              bottom: 2,
              right: 2,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: _darkBlue,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(
                  Icons.camera_alt,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoContent(IdCardModel card, String initials) {
    final photo = card.resolvedPhotoUrl;
    if (photo != null && photo.isNotEmpty) {
      return Image.network(
        photo,
        width: 86,
        height: 104,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return _buildInitialsPlaceholder(initials, card.employeeName);
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            color: Colors.white.withOpacity(0.1),
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
            ),
          );
        },
      );
    }

    return _buildInitialsPlaceholder(initials, card.employeeName);
  }

  Widget _buildInitialsPlaceholder(String initials, String fullName) {
    return Container(
      width: 86,
      height: 104,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1E3A8A), Color(0xFF0F172A)],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white24),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'PHOTO',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            initials,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 20,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  void _showPhotoOptionsDialog(IdCardModel card) {
    final urlController = TextEditingController(text: card.photoUrl ?? card.profileImage ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Row(
            children: const [
              Icon(Icons.account_box, color: _darkBlue),
              SizedBox(width: 8),
              Text('Employee Profile Photo', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 100,
                    height: 120,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _primaryBlue, width: 2),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _buildPhotoContent(card, card.employeeName.isNotEmpty ? card.employeeName[0] : 'E'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picker = ImagePicker();
                          final picked = await picker.pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 1024,
                            maxHeight: 1024,
                            imageQuality: 85,
                          );
                          if (picked == null || !ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          _showSnack('Uploading photo...');
                          final res = await EmployeeApiService().uploadProfilePhoto(picked);
                          if (!mounted) return;
                          if (res.isSuccess && res.data != null) {
                            final pic = (res.data!['profile_pic'] ?? res.data!['photo_url'] ?? '').toString();
                            setState(() {
                              _idCard = _idCard!.copyWith(photoUrl: pic, profileImage: pic);
                            });
                            _showSnack(res.message.isNotEmpty ? res.message : 'Profile photo uploaded.');
                          } else {
                            _showSnack(res.message.isNotEmpty ? res.message : 'Failed to upload photo.');
                          }
                        },
                        icon: const Icon(Icons.photo_library_outlined, size: 16),
                        label: const Text('Gallery', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picker = ImagePicker();
                          final picked = await picker.pickImage(
                            source: ImageSource.camera,
                            maxWidth: 1024,
                            maxHeight: 1024,
                            imageQuality: 85,
                          );
                          if (picked == null || !ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          _showSnack('Uploading photo...');
                          final res = await EmployeeApiService().uploadProfilePhoto(picked);
                          if (!mounted) return;
                          if (res.isSuccess && res.data != null) {
                            final pic = (res.data!['profile_pic'] ?? res.data!['photo_url'] ?? '').toString();
                            setState(() {
                              _idCard = _idCard!.copyWith(photoUrl: pic, profileImage: pic);
                            });
                            _showSnack(res.message.isNotEmpty ? res.message : 'Profile photo uploaded.');
                          } else {
                            _showSnack(res.message.isNotEmpty ? res.message : 'Failed to upload photo.');
                          }
                        },
                        icon: const Icon(Icons.camera_alt_outlined, size: 16),
                        label: const Text('Camera', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Or Update Photo URL:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: urlController,
                  decoration: InputDecoration(
                    hintText: 'https://example.com/photo.jpg',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text(
                  'Employee: ${card.employeeName} (${card.employeeId})',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                final res = await EmployeeApiService().deleteProfilePhoto();
                if (!mounted) return;
                if (res.isSuccess) {
                  setState(() {
                    _idCard = _idCard!.copyWith(photoUrl: '', profileImage: '');
                  });
                  _showSnack('Default digital avatar restored.');
                } else {
                  _showSnack(res.message.isNotEmpty ? res.message : 'Failed to reset photo.');
                }
              },
              child: const Text('Use Avatar', style: TextStyle(color: Colors.orange)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              onPressed: () async {
                final newUrl = urlController.text.trim();
                Navigator.of(ctx).pop();
                final res = await EmployeeApiService().updateProfilePhotoUrl(newUrl);
                if (!mounted) return;
                if (res.isSuccess) {
                  setState(() {
                    _idCard = _idCard!.copyWith(photoUrl: newUrl, profileImage: newUrl);
                  });
                  _showSnack('Profile photo updated.');
                } else {
                  _showSnack(res.message.isNotEmpty ? res.message : 'Failed to update photo URL.');
                }
              },
              child: const Text('Save URL'),
            ),
          ],
        );
      },
    );
  }

  Widget _idCardInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11, color: Colors.white.withOpacity(0.85))),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 11, color: Colors.white),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdCardFooter(IdCardModel card) {
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.white.withOpacity(0.3)),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Valid Until: ${card.expiryDate != null ? DateFormat('dd/MM/yyyy').format(card.expiryDate!) : 'N/A'}',
            style: TextStyle(fontSize: 10, color: Colors.white.withOpacity(0.8)),
          ),
          IdCardStatusBadge(status: card.status),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // ID CARD DETAILS SECTION
  // ---------------------------------------------------------------------
  Widget _buildIdCardDetails(IdCardModel card) {
    final dateFmt = DateFormat('MMMM dd, yyyy');

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.info_outline, color: _darkBlue),
                SizedBox(width: 8),
                Text(
                  'ID Card Details',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _darkBlue,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            IdCardDetailItem(label: 'ID Number', value: card.idNumber),
            IdCardDetailItem(
              label: 'Issue Date',
              value: card.issueDate != null
                  ? dateFmt.format(card.issueDate!)
                  : null,
              emptyText: 'Not issued',
            ),
            IdCardDetailItem(
              label: 'Expiry Date',
              value:
                  card.expiryDate != null ? dateFmt.format(card.expiryDate!) : null,
              emptyText: 'Not specified',
              status: card.expiryDate != null ? card.status : null,
            ),
            IdCardDetailItem(
              label: 'Employee Name',
              value: card.employeeName,
              emptyText: 'Not available',
            ),
            IdCardDetailItem(
              label: 'Department',
              value: card.department,
              emptyText: 'Not assigned',
            ),
            IdCardDetailItem(
              label: 'Designation',
              value: card.designation,
              emptyText: 'Not assigned',
            ),
            IdCardDetailItem(
              label: 'Join Date',
              value: card.joinDate != null ? dateFmt.format(card.joinDate!) : null,
              emptyText: 'Not available',
            ),
            IdCardDetailItem(
              label: 'Profile Photo',
              value: (card.profileImage != null && card.profileImage!.isNotEmpty)
                  ? 'Attached (Verified)'
                  : 'Digital Avatar Active',
            ),
            IdCardDetailItem(
              label: 'Employment Status',
              value: card.employmentStatus,
              emptyText: 'Not available',
              isLast: true,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // ACTIONS
  // ---------------------------------------------------------------------
  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _handlePrint,
            icon: const Icon(Icons.print),
            label: const Text('Print ID Card'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _handleShare,
            icon: const Icon(Icons.share),
            label: const Text('Share'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _primaryBlue,
              side: const BorderSide(color: _primaryBlue),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // EMPTY STATE
  // ---------------------------------------------------------------------
  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          const Icon(Icons.badge_outlined, size: 56, color: Color(0xFF6C757D)),
          const SizedBox(height: 15),
          const Text(
            'ID Card Not Available',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'Your ID card information is currently not available in the system.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF6C757D)),
          ),
          const SizedBox(height: 6),
          const Text(
            'Please contact HR or your manager for assistance with your ID card.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF6C757D)),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // BACK LINK
  // ---------------------------------------------------------------------
  Widget _buildBackLink() {
    return Center(
      child: TextButton.icon(
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back, size: 18, color: _primaryBlue),
        label: const Text(
          'Back to Employee Resources',
          style: TextStyle(
            color: _primaryBlue,
            fontWeight: FontWeight.w500,
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// STATUS BADGE  (lib/widgets/idcard/id_card_status_badge.dart)
// ============================================================================
class IdCardStatusBadge extends StatelessWidget {
  final IdCardStatus status;

  const IdCardStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    late final Color bg;
    late final Color fg;
    late final String label;

    switch (status) {
      case IdCardStatus.valid:
        bg = const Color(0xFFD4EDDA);
        fg = const Color(0xFF155724);
        label = 'VALID';
        break;
      case IdCardStatus.expired:
        bg = const Color(0xFFF8D7DA);
        fg = const Color(0xFF721C24);
        label = 'EXPIRED';
        break;
      case IdCardStatus.pending:
        bg = const Color(0xFFFFF3CD);
        fg = const Color(0xFF856404);
        label = 'PENDING';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

// ============================================================================
// DETAIL ITEM  (lib/widgets/idcard/id_card_detail_item.dart)
// ============================================================================
class IdCardDetailItem extends StatelessWidget {
  final String label;
  final String? value;
  final String emptyText;
  final IdCardStatus? status;
  final bool isLast;

  const IdCardDetailItem({
    super.key,
    required this.label,
    required this.value,
    this.emptyText = 'Not available',
    this.status,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && value!.trim().isNotEmpty;

    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Color(0xFF2C3E50),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFE9ECEF)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    hasValue ? value! : emptyText,
                    style: hasValue
                        ? const TextStyle(color: Colors.black87)
                        : const TextStyle(
                            color: Color(0xFF6C757D),
                            fontStyle: FontStyle.italic,
                          ),
                  ),
                ),
                if (status != null) IdCardStatusBadge(status: status!),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
