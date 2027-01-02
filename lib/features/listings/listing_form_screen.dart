import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/listing_repository.dart';
import 'data/supabase_listing_repository.dart';
import 'logic/listing_form_validator.dart';
import 'models/listing_models.dart';
import 'services/listing_image_uploader.dart';
import 'widgets/listing_form_fields.dart';

/// Chế độ hoạt động của biểu mẫu dùng chung.
enum ListingFormMode { create, edit }

/// Biểu mẫu dùng chung cho hai chức năng "Đăng tin" và "Sửa tin".
class ListingFormScreen extends StatefulWidget {
  const ListingFormScreen({
    super.key,
    required this.mode,
    this.existingListing,
    this.repository,
    this.galleryPicker,
    this.imageUploader,
    this.categories = kDefaultListingCategories,
  }) : assert(
         mode == ListingFormMode.create || existingListing != null,
         'Chế độ sửa tin cần truyền vào existingListing.',
       );

  final ListingFormMode mode;
  final Listing? existingListing;
  final ListingRepository? repository;
  final ListingGalleryPicker? galleryPicker;
  final ListingImageUploader? imageUploader;
  final List<ListingCategoryOption> categories;

  @override
  State<ListingFormScreen> createState() => _ListingFormScreenState();
}

class _ListingFormScreenState extends State<ListingFormScreen> {
  late final ListingRepository _repository;
  late final ListingGalleryPicker _galleryPicker;
  late final ListingImageUploader _imageUploader;
  late final List<ListingCategoryOption> _categories;

  late ListingPostType _postType;
  late final TextEditingController _titleController;
  late final TextEditingController _priceController;
  late final TextEditingController _descriptionController;
  late List<ListingFormPhoto> _photos;

  String? _selectedCategoryId;
  ListingCondition? _selectedCondition;

  String? _photoError;
  String? _titleError;
  String? _categoryError;
  String? _priceError;
  String? _conditionError;
  String? _descriptionError;

  bool _isFreeGift = false;
  String _savedPaidPriceText = '';

  bool _hasAttemptedSubmit = false;
  bool _isPickingPhoto = false;
  bool _isSubmitting = false;
  int _photoSequence = 0;

  bool get _isCreateMode => widget.mode == ListingFormMode.create;
  bool get _isSellPost => _postType == ListingPostType.sell;
  bool get _requirePositivePrice => _isSellPost && !_isFreeGift;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ListingsServiceLocator.repository;
    _galleryPicker = widget.galleryPicker ?? DeviceListingGalleryPicker();
    _imageUploader =
        widget.imageUploader ??
        (_repository is SupabaseListingRepository
            ? DeferredListingImageUploader()
            : MockListingImageUploader());

    final existing = widget.existingListing;
    _categories = _buildEffectiveCategories(existing?.categoryId);
    if (existing != null) {
      _postType = existing.postType;
      _isFreeGift = existing.isFree;
      _titleController = TextEditingController(text: existing.title);
      final initialPriceText = _isFreeGift
          ? '0'
          : ListingFormValidator.formatPrice(existing.price);
      if (!_isFreeGift && existing.price > 0) {
        _savedPaidPriceText = initialPriceText;
      }
      _priceController = TextEditingController(text: initialPriceText);
      _descriptionController = TextEditingController(
        text: existing.description,
      );
      _selectedCategoryId = _resolveInitialCategoryId(existing.categoryId);
      _selectedCondition = existing.condition;
      _photos = [
        for (var i = 0; i < existing.imageUrls.length; i++)
          ListingFormPhoto(
            id: 'existing_$i',
            label: _labelFromUrl(existing.imageUrls[i], index: i),
            sourceName: 'existing_$i.jpg',
            status: ListingPhotoUploadStatus.uploaded,
            bytes: ListingLocalImageCache.get(existing.imageUrls[i]),
            uploadedUrl: existing.imageUrls[i],
          ),
      ];
      _hydrateExistingPhotoBytes();
    } else {
      _postType = ListingPostType.sell;
      _titleController = TextEditingController();
      _priceController = TextEditingController();
      _descriptionController = TextEditingController();
      _selectedCategoryId = _categories.firstOrNull?.id;
      _selectedCondition = ListingCondition.likeNew;
      _photos = [];
    }
  }

  List<ListingCategoryOption> _buildEffectiveCategories(
    String? existingCategoryId,
  ) {
    final list = List<ListingCategoryOption>.from(widget.categories);
    if (existingCategoryId != null &&
        existingCategoryId.isNotEmpty &&
        !list.any((item) => item.id == existingCategoryId)) {
      list.add(
        ListingCategoryOption(
          id: existingCategoryId,
          label: listingCategoryLabel(existingCategoryId),
        ),
      );
    }
    return list;
  }

  Future<void> _hydrateExistingPhotoBytes() async {
    for (final photo in List<ListingFormPhoto>.from(_photos)) {
      final url = photo.uploadedUrl;
      if (photo.bytes != null || url == null || url.isEmpty) continue;
      final loaded = await _repository.loadListingImage(url);
      if (!mounted || loaded == null || loaded.isEmpty) continue;
      final index = _photos.indexWhere((item) => item.id == photo.id);
      if (index == -1) continue;
      setState(() {
        _photos[index] = _photos[index].copyWith(bytes: loaded);
      });
    }
  }

  String? _resolveInitialCategoryId(String categoryId) {
    final exists = _categories.any((item) => item.id == categoryId);
    return exists ? categoryId : _categories.firstOrNull?.id;
  }

  String _labelFromUrl(String url, {required int index}) {
    final segments = url.split('/');
    final fileName = segments.isNotEmpty ? segments.last : '';
    final cleaned = fileName
        .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
        .replaceAll('_', ' ')
        .trim();
    if (cleaned.isEmpty) return 'Ảnh ${index + 1}';
    return cleaned.length > 14 ? 'Ảnh ${index + 1}' : cleaned;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickPhotosFromGallery() async {
    if (_isSubmitting || _isPickingPhoto) return;

    setState(() => _isPickingPhoto = true);
    try {
      final pickedImages = await _galleryPicker.pickImagesFromGallery();
      if (!mounted || pickedImages.isEmpty) return;

      for (final image in pickedImages) {
        await _uploadPickedImage(image);
      }
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _photoError = 'Không thể mở thư viện ảnh. Vui lòng cấp quyền truy cập ảnh và thử lại.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _photoError = 'Không thể đọc ảnh từ thư viện. Vui lòng thử lại.';
      });
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  Future<void> _uploadPickedImage(PickedListingImage picked) async {
    _photoSequence++;
    final photoId = 'upload_$_photoSequence';
    final displayLabel = picked.name.trim().isEmpty
        ? 'Ảnh $_photoSequence'
        : picked.name;

    final pendingPhoto = ListingFormPhoto(
      id: photoId,
      label: displayLabel,
      sourceName: picked.name.isEmpty
          ? 'photo_$_photoSequence.jpg'
          : picked.name,
      status: ListingPhotoUploadStatus.uploading,
      bytes: picked.bytes,
    );

    setState(() {
      _photos.add(pendingPhoto);
      _photoError = null;
    });

    await _runPhotoUpload(
      photoId: photoId,
      sourceName: pendingPhoto.sourceName,
      bytes: picked.bytes,
    );
  }

  Future<void> _retryPhotoUpload(int index) async {
    if (_isSubmitting || index < 0 || index >= _photos.length) return;
    final current = _photos[index];
    if (!current.hasError) return;

    final bytes = current.bytes;
    if (bytes == null) {
      setState(() {
        _photoError =
            'Không còn dữ liệu ảnh để thử lại. Vui lòng chọn lại ảnh.';
      });
      return;
    }

    setState(() {
      _photos[index] = current.copyWith(
        status: ListingPhotoUploadStatus.uploading,
        clearError: true,
      );
      _photoError = null;
    });

    await _runPhotoUpload(
      photoId: current.id,
      sourceName: current.sourceName,
      bytes: bytes,
    );
  }

  Future<void> _runPhotoUpload({
    required String photoId,
    required String sourceName,
    required Uint8List bytes,
  }) async {
    try {
      final uploadedUrl = await _imageUploader.uploadImage(
        sourceName: sourceName,
        bytes: bytes,
      );
      if (!mounted) return;

      final index = _photos.indexWhere((photo) => photo.id == photoId);
      if (index == -1) return;

      setState(() {
        _photos[index] = _photos[index].copyWith(
          status: ListingPhotoUploadStatus.uploaded,
          uploadedUrl: uploadedUrl,
          clearError: true,
        );
        _photoError = _hasAttemptedSubmit
            ? ListingFormValidator.validatePhotos(_photos)
            : _photos.any((photo) => photo.hasError)
            ? _photoError
            : null;
      });
    } on ListingImageUploadException catch (error) {
      if (!mounted) return;

      final index = _photos.indexWhere((photo) => photo.id == photoId);
      if (index == -1) return;

      setState(() {
        _photos[index] = _photos[index].copyWith(
          status: ListingPhotoUploadStatus.failed,
          errorMessage: error.message,
        );
        _photoError = error.message;
      });
    } catch (_) {
      if (!mounted) return;

      final index = _photos.indexWhere((photo) => photo.id == photoId);
      if (index == -1) return;

      const fallbackMessage = 'Tải ảnh thất bại. Chạm vào ảnh để thử lại.';
      setState(() {
        _photos[index] = _photos[index].copyWith(
          status: ListingPhotoUploadStatus.failed,
          errorMessage: fallbackMessage,
        );
        _photoError = fallbackMessage;
      });
    }
  }

  void _removePhoto(int index) {
    if (_isSubmitting || index < 0 || index >= _photos.length) return;
    setState(() {
      _photos.removeAt(index);
      if (_hasAttemptedSubmit) {
        _photoError = ListingFormValidator.validatePhotos(_photos);
      } else if (!_photos.any((photo) => photo.hasError)) {
        _photoError = null;
      }
    });
  }

  void _handleTitleChanged(String value) {
    if (!_hasAttemptedSubmit && _titleError == null) return;
    setState(() => _titleError = ListingFormValidator.validateTitle(value));
  }

  void _handleFreeGiftChanged(bool enabled) {
    if (_isSubmitting || !_isSellPost) return;
    setState(() {
      if (enabled) {
        final currentText = _priceController.text.trim();
        final parsed = ListingFormValidator.parsePrice(currentText);
        if (parsed != null && parsed > 0) {
          _savedPaidPriceText = currentText;
        }
        _isFreeGift = true;
        _priceController.text = '0';
        _priceError = null;
      } else {
        _isFreeGift = false;
        _priceController.text = _savedPaidPriceText;
        _priceError = _hasAttemptedSubmit
            ? ListingFormValidator.validatePrice(
                _priceController.text,
                requirePositive: true,
              )
            : null;
      }
    });
  }

  void _handlePostTypeChanged(bool isSelling) {
    if (_isSubmitting) return;
    setState(() {
      _postType = isSelling ? ListingPostType.sell : ListingPostType.buy;
      if (!isSelling && _isFreeGift) {
        _isFreeGift = false;
        _priceController.text = _savedPaidPriceText;
      }

      final trimmed = _priceController.text.trim();
      final parsed = ListingFormValidator.parsePrice(trimmed);
      if (trimmed.isEmpty && !_hasAttemptedSubmit) {
        _priceError = null;
      } else if (!isSelling) {
        final shouldValidate =
            _hasAttemptedSubmit ||
            _priceError != null ||
            trimmed.startsWith('-');
        _priceError = shouldValidate
            ? ListingFormValidator.validatePrice(
                trimmed,
                requirePositive: false,
              )
            : null;
      } else {
        final shouldValidate =
            _hasAttemptedSubmit ||
            _priceError != null ||
            trimmed.startsWith('-') ||
            (_requirePositivePrice && parsed == 0);
        _priceError = shouldValidate
            ? ListingFormValidator.validatePrice(
                trimmed,
                requirePositive: _requirePositivePrice,
              )
            : null;
      }
    });
  }

  void _handlePriceChanged(String value) {
    final validationError = ListingFormValidator.validatePrice(
      value,
      requirePositive: _requirePositivePrice,
    );
    final trimmed = value.trim();
    final parsed = ListingFormValidator.parsePrice(trimmed);
    if (_isSellPost && !_isFreeGift && parsed != null && parsed > 0) {
      _savedPaidPriceText = trimmed;
    }
    final shouldShowImmediately =
        _hasAttemptedSubmit ||
        trimmed.startsWith('-') ||
        (_requirePositivePrice && parsed == 0) ||
        _priceError != null;
    if (!shouldShowImmediately) return;

    setState(() {
      _priceError = trimmed.isEmpty && !_hasAttemptedSubmit
          ? null
          : validationError;
    });
  }

  void _handleDescriptionChanged(String value) {
    if (!_hasAttemptedSubmit && _descriptionError == null) return;
    setState(
      () => _descriptionError = ListingFormValidator.validateDescription(value),
    );
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    final result = ListingFormValidator.validateAll(
      photos: _photos,
      title: _titleController.text,
      categoryId: _selectedCategoryId,
      priceText: _priceController.text,
      condition: _selectedCondition,
      description: _descriptionController.text,
      requirePositivePrice: _requirePositivePrice,
    );

    setState(() {
      _hasAttemptedSubmit = true;
      _photoError = result.photoError;
      _titleError = result.titleError;
      _categoryError = result.categoryError;
      _priceError = result.priceError;
      _conditionError = result.conditionError;
      _descriptionError = result.descriptionError;
    });

    if (!result.isValid) {
      return;
    }

    final uploadedUrls = _photos
        .where((photo) => photo.isUploaded)
        .map((photo) => photo.uploadedUrl!)
        .toList();

    setState(() => _isSubmitting = true);
    try {
      final Listing savedListing;
      if (_isCreateMode) {
        savedListing = await _repository.createListing(
          CreateListingInput(
            postType: _postType,
            title: _titleController.text.trim(),
            categoryId: _selectedCategoryId!,
            price: result.parsedPrice!,
            condition: _selectedCondition!,
            description: _descriptionController.text.trim(),
            imageUrls: uploadedUrls,
          ),
        );
      } else {
        savedListing = await _repository.updateListing(
          listingId: widget.existingListing!.id,
          input: UpdateListingInput(
            title: _titleController.text.trim(),
            categoryId: _selectedCategoryId!,
            price: result.parsedPrice!,
            condition: _selectedCondition!,
            description: _descriptionController.text.trim(),
            imageUrls: uploadedUrls,
          ),
        );
      }

      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      final confirmationMessage = _isCreateMode
          ? 'Đã đăng tin "${savedListing.title}".'
          : 'Đã cập nhật tin "${savedListing.title}".';
      Navigator.of(context).pop(savedListing);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(confirmationMessage)));
    } on ListingException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('ListingFormScreen submit error: $error\n$stackTrace');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Không thể lưu bài đăng lúc này. Vui lòng thử lại.'),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appBarTitle = _isCreateMode ? 'Đăng tin' : 'Sửa tin';
    final submitLabel = _isCreateMode ? 'Đăng tin' : 'Lưu thay đổi';
    final addPhotoIcon = _isCreateMode
        ? Icons.add_a_photo_outlined
        : Icons.add_photo_alternate_outlined;

    final photoPreviews = _photos
        .map(
          (photo) => ListingPhotoPreview(
            id: photo.id,
            imageUrl: photo.uploadedUrl,
            imageBytes: photo.bytes,
            label: photo.label,
            isUploading: photo.isUploading,
            hasError: photo.hasError,
          ),
        )
        .toList();

    return Scaffold(
      backgroundColor: ListingFormColors.background,
      appBar: AppBar(
        backgroundColor: ListingFormColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 4,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back,
            color: ListingFormColors.textPrimary,
          ),
          onPressed: _isSubmitting
              ? null
              : () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          appBarTitle,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: ListingFormColors.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_isCreateMode) ...[
                          ListingPostTypeSwitch(
                            isSelling: _postType == ListingPostType.sell,
                            onChanged: _handlePostTypeChanged,
                          ),
                          const SizedBox(height: 20),
                        ],
                        ListingPhotoPickerSection(
                          photos: photoPreviews,
                          addIcon: addPhotoIcon,
                          errorText: _photoError,
                          onAddPhoto: _pickPhotosFromGallery,
                          onRemovePhoto: _removePhoto,
                          onRetryPhoto: _retryPhotoUpload,
                        ),
                        const SizedBox(height: 18),
                        ListingTextField(
                          label: 'Tiêu đề',
                          controller: _titleController,
                          hintText: 'VD: Giáo trình Giải tích 1',
                          errorText: _titleError,
                          enabled: !_isSubmitting,
                          onChanged: _handleTitleChanged,
                        ),
                        const SizedBox(height: 18),
                        ListingDropdownField<String>(
                          label: 'Danh mục',
                          value: _selectedCategoryId,
                          items: _categories
                              .map((category) => category.id)
                              .toList(),
                          itemLabelBuilder: (id) =>
                              listingCategoryLabel(id, categories: _categories),
                          hintText: 'Chọn danh mục',
                          errorText: _categoryError,
                          onChanged: _isSubmitting
                              ? null
                              : (value) {
                                  setState(() {
                                    _selectedCategoryId = value;
                                    if (_hasAttemptedSubmit) {
                                      _categoryError =
                                          ListingFormValidator.validateCategory(
                                            value,
                                          );
                                    }
                                  });
                                },
                        ),
                        const SizedBox(height: 18),
                        if (_isSellPost) ...[
                          ListingFreeGiftSwitch(
                            value: _isFreeGift,
                            enabled: !_isSubmitting,
                            onChanged: _handleFreeGiftChanged,
                          ),
                          const SizedBox(height: 14),
                        ],
                        ListingTextField(
                          key: const Key('listing_price_field'),
                          label: _postType == ListingPostType.buy
                              ? 'Ngân sách dự kiến'
                              : 'Giá bán',
                          controller: _priceController,
                          hintText: '85.000',
                          suffixText: 'đ',
                          errorText: _priceError,
                          enabled: !_isSubmitting && !(_isSellPost && _isFreeGift),
                          keyboardType: const TextInputType.numberWithOptions(
                            signed: true,
                          ),
                          onChanged: _handlePriceChanged,
                        ),
                        const SizedBox(height: 18),
                        ListingDropdownField<ListingCondition>(
                          label: 'Tình trạng',
                          value: _selectedCondition,
                          items: ListingCondition.values,
                          itemLabelBuilder: (condition) => condition.label,
                          hintText: 'Chọn tình trạng',
                          errorText: _conditionError,
                          onChanged: _isSubmitting
                              ? null
                              : (value) {
                                  setState(() {
                                    _selectedCondition = value;
                                    if (_hasAttemptedSubmit) {
                                      _conditionError =
                                          ListingFormValidator.validateCondition(
                                            value,
                                          );
                                    }
                                  });
                                },
                        ),
                        const SizedBox(height: 18),
                        ListingTextField(
                          label: 'Mô tả',
                          controller: _descriptionController,
                          hintText: 'Mô tả chi tiết tình trạng sản phẩm và nơi hẹn xem hàng...',
                          errorText: _descriptionError,
                          enabled: !_isSubmitting,
                          keyboardType: TextInputType.multiline,
                          minLines: 4,
                          maxLines: 6,
                          onChanged: _handleDescriptionChanged,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              color: ListingFormColors.background,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _isSubmitting ? null : _handleSubmit,
                      style: FilledButton.styleFrom(
                        backgroundColor: ListingFormColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text(submitLabel),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
