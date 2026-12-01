import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/snack.dart';
import '../../data/storage/receiving_repository.dart';
import '../../domain/models.dart';
import '../../services/camera/camera_service.dart' show CameraScene;

enum AppScreen { group, landing, setup, capture, review, tag, tagAssigned }

@immutable
class SessionState {
  const SessionState({
    this.screen = AppScreen.group,
    this.batch,
    this.draft,
    this.assignedTag,
    this.pendingResume,
    this.assignedTags = const [],
    this.assignedThumbs = const [],
    this.tagTarget,
    this.retakeStep,
    this.retakeExtra,
    this.reviewFocus,
    this.reviewApproved = const {},
    this.epoch = 0,
  });

  final AppScreen screen;

  /// The active batch (R-X.6).
  final Batch? batch;

  /// The item being captured (R-C.26).
  final InProgressItem? draft;

  /// The tag read on Tag Assignment, before the item is saved (R-T.10).
  final String? assignedTag;

  /// An interrupted item found at launch, waiting for the resume prompt.
  final InProgressItem? pendingResume;

  /// With several items: the tags read so far, in order (R-C.79). The last
  /// one read is also [assignedTag].
  final List<String> assignedTags;

  /// The snapshot taken when each tag was read, in step with [assignedTags]
  /// (null for a tag typed by hand). Kept in memory only, for the tag strip.
  final List<Uint8List?> assignedThumbs;

  /// With several items: the tile (0-based) being scanned again from the end
  /// screen; null means the next empty tile.
  final int? tagTarget;

  /// One photo retaken from Review item (R-C.69): the step being shot again.
  /// The camera comes back to Review item when it is saved.
  final int? retakeStep;

  /// With [retakeStep]: the index of the extra photo being shot again, or null
  /// for the step's first photo (R-C.73).
  final int? retakeExtra;

  /// The photo just retaken (step, 0-based, times 10, plus 1 + the extra's index): Review item scrolls to
  /// it when it opens and then clears this (R-C.70).
  final int? reviewFocus;

  /// The photos marked Good on Review photos, by the same key as [reviewFocus]
  /// (R-C.89). Kept here so they survive a retake.
  final Set<int> reviewApproved;

  /// Bumped by the emulator's jump buttons so a screen that is already
  /// showing is rebuilt at its new step. Dev tool only.
  final int epoch;

  SessionState copyWith({
    AppScreen? screen,
    Batch? batch,
    InProgressItem? draft,
    String? assignedTag,
    bool clearDraft = false,
    bool clearTag = false,
    bool clearResume = false,
    List<String>? assignedTags,
    List<Uint8List?>? assignedThumbs,
    int? tagTarget,
    bool clearTagTarget = false,
    int? retakeStep,
    int? retakeExtra,
    bool clearRetake = false,
    int? reviewFocus,
    bool clearFocus = false,
    Set<int>? reviewApproved,
    int? epoch,
  }) => SessionState(
    screen: screen ?? this.screen,
    batch: batch ?? this.batch,
    draft: clearDraft ? null : (draft ?? this.draft),
    assignedTag: clearTag ? null : (assignedTag ?? this.assignedTag),
    assignedTags: clearTag ? const [] : (assignedTags ?? this.assignedTags),
    assignedThumbs: clearTag ? const [] : (assignedThumbs ?? this.assignedThumbs),
    tagTarget: clearTag || clearTagTarget ? null : (tagTarget ?? this.tagTarget),
    pendingResume: clearResume ? null : pendingResume,
    retakeStep: clearRetake ? null : (retakeStep ?? this.retakeStep),
    retakeExtra: clearRetake ? null : (retakeExtra ?? this.retakeExtra),
    reviewFocus: clearFocus ? null : (reviewFocus ?? this.reviewFocus),
    reviewApproved: reviewApproved ?? this.reviewApproved,
    epoch: epoch ?? this.epoch,
  );
}

/// Owns the core loop: which screen is showing, the active batch and the
/// item in progress. Every draft change is saved right away (R-C.28).
class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => const SessionState();

  ReceivingRepository get _repo => ref.read(repositoryProvider);

  /// Called once at launch with the stored draft, if any. Only the user who
  /// started it is offered to resume (R-C.29); sign-in is out of scope, so
  /// the fixed test user always matches [inferred].
  void offerResume(InProgressItem? draft) {
    if (draft == null || draft.owner != TestIdentity.user) return;
    state = SessionState(pendingResume: draft);
  }

  /// "Continue" in the resume prompt: back to the step the user left.
  Future<void> resume() async {
    final draft = state.pendingResume;
    if (draft == null) return;
    final batch = await _repo.getBatch(draft.batchId);
    state = SessionState(
      screen: draft.phase == DraftPhase.tag ? AppScreen.tag : AppScreen.capture,
      batch: batch,
      draft: draft,
    );
  }

  /// "Start new": the interrupted item is discarded and the landing page
  /// stays as the first screen (R-C.27, R-S.24).
  Future<void> discardInterrupted() async {
    final draft = state.pendingResume ?? state.draft;
    if (draft != null) await _repo.discardDraft(draft);
    state = const SessionState(screen: AppScreen.landing);
  }

  /// "Start new receiving" on the landing page (R-S.24).
  void startNewReceiving() {
    state = state.copyWith(screen: AppScreen.setup);
  }

  bool get hasUnfinishedItem => state.draft != null || state.pendingResume != null;

  /// Back to the unfinished item, at the step it was left (R-C.35).
  void resumeOpenDraft() {
    if (state.pendingResume != null) {
      resume();
      return;
    }
    final draft = state.draft;
    if (draft == null) return;
    state = state.copyWith(
      screen: draft.phase == DraftPhase.tag ? AppScreen.tag : AppScreen.capture,
    );
  }

  Future<void> startBatch({
    required String? vendor,
    required String? po,
    required DateTime deliveryDate,
    required List<String> invoicePhotoIds,
    bool detailsSkipped = false,
  }) async {
    // A new session: the tag numbers saved before can be used again (R-T.24).
    await _repo.clearSavedItems();
    final batch = await _repo.createBatch(
      vendor: vendor,
      po: po,
      deliveryDate: deliveryDate,
      invoicePhotoIds: invoicePhotoIds,
      detailsSkipped: detailsSkipped,
    );
    final draft = InProgressItem(batchId: batch.id, owner: TestIdentity.user);
    await _repo.saveDraft(draft);
    state = SessionState(screen: AppScreen.capture, batch: batch, draft: draft);
  }

  Future<void> updateDraft(InProgressItem draft) async {
    state = state.copyWith(draft: draft);
    await _repo.saveDraft(draft);
  }

  /// Closing the camera keeps the item for resuming (R-C.26) and returns to
  /// the landing page (R-S.25).
  void closeCamera() => goToLanding();

  /// The landing page, keeping the open batch and any unfinished item.
  void goToLanding() {
    state = SessionState(screen: AppScreen.landing, batch: state.batch, draft: state.draft);
  }

  /// Step 5 done: look over all five photos before the tag (R-C.50).
  ///
  /// [focus] is the step whose photo was just replaced; Review item scrolls to it.
  void goToReview({int? focus, bool keepApproved = false}) {
    state = state.copyWith(
      screen: AppScreen.review,
      clearTag: true,
      clearRetake: true,
      reviewFocus: focus,
      clearFocus: focus == null,
      // A replaced photo has to be approved again; a fresh review starts clean.
      reviewApproved: focus != null
          ? ({...state.reviewApproved}..remove(focus))
          : (keepApproved ? state.reviewApproved : <int>{}),
    );
  }

  /// A photo of [step] (0-based) was deleted on Review photos (R-C.91): the
  /// [left] photos the step still has stay approved (the keys of its extra
  /// photos shift down), none left means nothing to approve.
  void forgetReviewApproval(int step, {required int left}) {
    state = state.copyWith(
      reviewApproved: {
        for (final k in state.reviewApproved)
          if (k ~/ 10 != step) k,
        for (var j = 0; j < left; j++) step * 10 + j,
      },
    );
  }

  /// Good on Review photos (R-C.89).
  void approveReviewPhoto(int key) {
    state = state.copyWith(reviewApproved: {...state.reviewApproved, key});
  }

  /// Review item has scrolled to the replaced photo (R-C.70).
  void clearReviewFocus() {
    if (state.reviewFocus != null) state = state.copyWith(clearFocus: true);
  }

  /// Retake one photo from Review item (R-C.69): the camera opens at [step] and
  /// returns to Review item once the new photo is saved.
  void retakePhoto(int step, {int? extra}) {
    state = state.copyWith(screen: AppScreen.capture, retakeStep: step, retakeExtra: extra);
  }

  /// Retake all from Review pictures: back to step 1 with every photo removed,
  /// so the strip shows the steps are empty again. The item's data (name, GTIN,
  /// lot, date) is kept and read again as each step is shot (R-C.51).
  Future<void> retakeItem() async {
    final draft = state.draft!;
    // Photos reused from another item belong to it and stay in storage.
    await _repo.deletePhotos(draft.ownPhotoIds);
    await updateDraft(
      draft.copyWith(
        step: 1,
        phase: DraftPhase.capture,
        photoIds: const [null, null, null, null, null],
        extraPhotos: const {},
        photosReused: false,
      ),
    );
    state = state.copyWith(screen: AppScreen.capture, epoch: state.epoch + 1);
  }

  /// Assign tag: on to scanning. With [many] tags are scanned one after
  /// another until Done, one item per tag (R-C.89, R-C.90).
  ///
  /// [base] is a draft to carry over in the same step (the reused photos of a
  /// match, R-C.109), so the camera never shows a half-changed item between.
  Future<void> goToTag({bool many = false, InProgressItem? base}) async {
    final draft = (base ?? state.draft!).copyWith(phase: DraftPhase.tag, many: many);
    state = state.copyWith(draft: draft, screen: AppScreen.tag, clearTag: true);
    await _repo.saveDraft(draft);
  }

  /// "Discard item" on Cancel this item? (spec 03 §6).
  Future<void> discardItem() async {
    final draft = state.draft;
    if (draft != null) await _repo.discardDraft(draft);
    state = SessionState(screen: AppScreen.landing, batch: state.batch);
    showAppSnack("${draft?.name ?? 'Item'} discarded. Photos weren't saved.");
  }

  /// A tag was read. With one item it is the end of scanning; with several it
  /// fills the next empty tile (or the tile being scanned again) and the camera
  /// stays until every tile has a tag (R-C.80).
  void tagRead(String tag, {Uint8List? thumb}) {
    final many = state.draft?.many ?? false;
    if (!many) {
      state = state.copyWith(screen: AppScreen.tagAssigned, assignedTag: tag);
      return;
    }
    final tags = [...state.assignedTags];
    final thumbs = [...state.assignedThumbs];
    final target = state.tagTarget;
    if (target != null && target < tags.length) {
      tags[target] = tag;
      thumbs[target] = thumb;
    } else {
      tags.add(tag);
      thumbs.add(thumb);
    }
    // Even the last tag stays on the camera screen so its snapshot can fill its
    // tile first; the screen then calls [showTagsAssigned] (R-C.83).
    state = state.copyWith(
      screen: AppScreen.tag,
      assignedTag: tag,
      assignedTags: tags,
      assignedThumbs: thumbs,
      clearTagTarget: true,
    );
  }

  /// Every tag is in: on to the Scan completed list (R-C.83).
  void showTagsAssigned() {
    if (state.screen == AppScreen.tag) state = state.copyWith(screen: AppScreen.tagAssigned);
  }

  /// The pencil on a card of the end screen: scan tile [index] again (R-C.80).
  void reassignTagAt(int index) {
    final old = state.assignedTags[index];
    state = state.copyWith(screen: AppScreen.tag, tagTarget: index);
    showAppSnack('$old unassigned. Scan a new tag.');
  }

  /// Swipe left on a card of the end list: the tag (and its item) is dropped
  /// (R-T.21). With none left the camera opens for a new tag. Returns the tag.
  String removeTagAt(int index) {
    final tags = [...state.assignedTags];
    final thumbs = [...state.assignedThumbs];
    final old = tags.removeAt(index);
    if (index < thumbs.length) thumbs.removeAt(index);
    state = state.copyWith(
      screen: tags.isEmpty ? AppScreen.tag : AppScreen.tagAssigned,
      assignedTags: tags,
      assignedThumbs: thumbs,
      assignedTag: tags.isEmpty ? null : tags.last,
      clearTagTarget: true,
    );
    return old;
  }

  /// Undo of [removeTagAt].
  void restoreTagAt(int index, String tag) {
    final tags = [...state.assignedTags]..insert(index.clamp(0, state.assignedTags.length), tag);
    state = state.copyWith(
      screen: AppScreen.tagAssigned,
      assignedTags: tags,
      assignedThumbs: [...tags.map((_) => null)],
      assignedTag: tags.last,
    );
  }

  /// Re-assign tag (new mode): release the tag, scan again (R-T.13).
  void reassignTag() {
    final old = state.assignedTag;
    state = state.copyWith(screen: AppScreen.tag, clearTag: true);
    if (old != null) showAppSnack('$old unassigned. Scan a new tag.');
  }

  /// Emulator jump buttons (dev tool, not product behavior): go straight to
  /// the landing page, New receiving, a capture step (`'1'` to `'5'`) or Tag Assignment. Starts
  /// a demo batch first when none is open, and fills the item from the mock
  /// controls so later steps look as they would mid-capture.
  Future<void> devJump(String target) async {
    if (target == 'group') {
      state = SessionState(batch: state.batch, draft: state.draft);
      return;
    }
    // Group A or B, then the landing page, as the group page does (R-S.30).
    if (target == 'groupA' || target == 'groupB' || target == 'groupC') {
      ref.read(studyGroupProvider.notifier).choose(
        switch (target) {
          'groupA' => StudyGroup.a,
          'groupB' => StudyGroup.b,
          _ => StudyGroup.c,
        },
      );
      state = SessionState(screen: AppScreen.landing, batch: state.batch, draft: state.draft);
      return;
    }
    if (target == 'landing') {
      state = SessionState(screen: AppScreen.landing, batch: state.batch, draft: state.draft);
      return;
    }
    if (target == 'setup') {
      closeCamera();
      return;
    }
    if (state.batch == null || state.draft == null) {
      await startBatch(
        vendor: 'Demo vendor',
        po: null,
        deliveryDate: DateTime.now(),
        invoicePhotoIds: const [],
        detailsSkipped: true,
      );
    }
    final demo = ref.read(demoProvider);
    final isTag = target == 'tag';
    final isReview = target == 'review';
    final step = isTag || isReview ? 5 : int.parse(target);
    // A fresh draft, so jumping back to an earlier step clears later fields.
    final draft = InProgressItem(
      batchId: state.batch!.id,
      owner: TestIdentity.user,
      step: step,
      phase: isTag ? DraftPhase.tag : DraftPhase.capture,
      name: step > 1 ? 'Demo item' : null,
      gtin: step > 1 ? demo.scanGtin : null,
      lot: step > 2 ? demo.lot : null,
      bestBy: step > 2 ? demo.bestBy : null,
      savedThisSession: state.draft!.savedThisSession,
      // The sample photos of the steps already done, so the strip and Review
      // pictures show something.
      photoIds: [
        for (var i = 1; i <= 5; i++)
          if (i < step || (isTag || isReview)) 'asset:${CameraScene.forStep(i).asset}' else null,
      ],
    );
    await updateDraft(draft);
    state = state.copyWith(
      screen: isTag
          ? AppScreen.tag
          : isReview
          ? AppScreen.review
          : AppScreen.capture,
      clearTag: true,
      epoch: state.epoch + 1,
    );
  }

  /// Saves the item, or one item per tag when there are several (R-C.79):
  /// they share the name, data and photos; the later ones reuse the first
  /// one's photos. Returns how many items were saved.
  Future<int> _commit() async {
    final draft = state.draft!;
    if (!draft.many) {
      await _repo.commitItem(
        draft: draft,
        qrTag: state.assignedTag!,
        vendor: state.batch?.vendor,
      );
      return 1;
    }
    final tags = state.assignedTags;
    for (var i = 0; i < tags.length; i++) {
      await _repo.commitItem(
        draft: i == 0 ? draft : draft.copyWith(photosReused: true),
        qrTag: tags[i],
        vendor: state.batch?.vendor,
      );
    }
    return tags.length;
  }

  /// Scan next item (R-T.11).
  Future<void> scanNext() async {
    final tag = state.assignedTag!;
    final first = state.assignedTags.isEmpty ? tag : state.assignedTags.first;
    final many = state.draft!.many;
    final count = await _commit();
    final saved = state.draft!.savedThisSession + count;
    final draft = InProgressItem(
      batchId: state.batch!.id,
      owner: TestIdentity.user,
      savedThisSession: saved,
    );
    await _repo.saveDraft(draft);
    state = SessionState(screen: AppScreen.capture, batch: state.batch, draft: draft);
    showAppSnack(
      many ? '$count items saved. Scan the next item.' : 'Item saved with $first. Scan the next item.',
      onCamera: true,
    );
  }

  /// Finish scanning (R-T.12). Nothing is sent in the prototype, so the
  /// message uses the saved-on-device wording.
  Future<void> finish() async {
    final vendor = state.batch?.vendor;
    final saved = await _commit();
    final count = state.draft!.savedThisSession + saved;
    state = const SessionState(screen: AppScreen.landing);
    final items = count == 1 ? '1 item' : '$count items';
    showAppSnack(
      '${vendor == null ? 'Batch' : '$vendor batch'} saved. $items saved to local cache.',
      success: true,
    );
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
