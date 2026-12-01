import 'dart:typed_data';

import 'package:dock_scanner/data/storage/receiving_repository.dart';
import 'package:dock_scanner/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';

void main() {
  late ReceivingRepository repo;

  setUp(() async {
    repo = await ReceivingRepository.open(newIdbFactoryMemory());
  });

  test('batch ids are sequential B-0001', () async {
    final a = await repo.createBatch(
        vendor: 'Sysco Foods', po: '4500-1', deliveryDate: DateTime(2026, 10, 23), invoicePhotoIds: ['x']);
    final b = await repo.createBatch(
        vendor: null, po: null, deliveryDate: DateTime(2026, 10, 23), invoicePhotoIds: const [], detailsSkipped: true);
    expect(a.id, 'B-0001');
    expect(b.id, 'B-0002');
    expect((await repo.getBatch('B-0002'))!.detailsSkipped, isTrue);
  });

  test('photos round-trip as bytes', () async {
    final id = await repo.savePhoto(Uint8List.fromList([1, 2, 3, 255]), width: 4, height: 1);
    final p = await repo.getPhoto(id);
    expect(p!.jpeg, [1, 2, 3, 255]);
  });

  test('extra photos of steps 2 and 4 are saved with the draft and the item (R-C.72)', () async {
    final factory = newIdbFactoryMemory();
    var r = await ReceivingRepository.open(factory);
    final draft = const InProgressItem(
      batchId: 'B-0001',
      owner: 'u',
      step: 4,
      photoIds: ['a', 'b', 'c', 'd', null],
      extraPhotos: {
        2: ['b2', 'b3'],
        4: ['d2'],
      },
    );
    await r.saveDraft(draft);
    r.close();
    r = await ReceivingRepository.open(factory);
    final back = (await r.loadDraft())!;
    expect(back.extraPhotos[2], ['b2', 'b3']);
    expect(back.extraPhotos[4], ['d2']);
    expect(back.photoCount(2), 3);
    expect(back.ownPhotoIds, containsAll(['b2', 'b3', 'd2']));
    expect(back.copyWith(photosReused: true).ownPhotoIds, ['a'], reason: 'reused photos belong to the matched item');
    expect(back.withFreshPhoto(2, 'x').extraPhotos.containsKey(2), isFalse);
    expect(back.withPhoto(2, 'x').extraPhotos[2], ['b2', 'b3'], reason: 'a retake keeps the extras');
  });

  test('draft survives reopening the database', () async {
    final factory = newIdbFactoryMemory();
    var r = await ReceivingRepository.open(factory);
    await r.saveDraft(const InProgressItem(batchId: 'B-0001', owner: 'u', step: 4, lot: 'B8491'));
    r.close();
    r = await ReceivingRepository.open(factory);
    final d = await r.loadDraft();
    expect(d!.step, 4);
    expect(d.lot, 'B8491');
  });

  test('a new session forgets the saved items, so their tags can be used again (R-T.24)', () async {
    final photo = await repo.savePhoto(Uint8List.fromList([1, 2, 3]), width: 1, height: 1);
    final draft = InProgressItem(
        batchId: 'B-0001', owner: 'u', gtin: '00036000291452', lot: 'L1', name: 'X',
        photoIds: [photo, null, null, null, null]);
    await repo.saveDraft(draft);
    await repo.commitItem(draft: draft, qrTag: 'QR-100001', vendor: 'V');
    expect(await repo.itemByTag('QR-100001'), isNotNull);

    await repo.clearSavedItems();
    expect(await repo.itemByTag('QR-100001'), isNull);
    expect(await repo.getPhoto(photo), isNull, reason: 'the photos go with the items');
    // The same tag is free again.
    await repo.saveDraft(draft);
    await repo.commitItem(draft: draft, qrTag: 'QR-100001', vendor: 'V');
    expect(await repo.itemByTag('QR-100001'), isNotNull);
  });

  test('commit is atomic and the tag index is unique (R-T.16)', () async {
    const draft = InProgressItem(
        batchId: 'B-0001', owner: 'u', gtin: '00036000291452', lot: 'L1', name: 'X', bestBy: '10/24/2026');
    await repo.saveDraft(draft);
    await repo.commitItem(draft: draft, qrTag: 'QR-100001', vendor: 'V');
    expect(await repo.loadDraft(), isNull, reason: 'commit clears the draft');
    expect((await repo.itemByTag('QR-100001'))!.lot, 'L1');
    expect((await repo.itemByGtinLot('00036000291452', 'L1'))!.qrTag, 'QR-100001');

    await repo.saveDraft(draft);
    await expectLater(
      repo.commitItem(draft: draft, qrTag: 'QR-100001', vendor: 'V'),
      throwsA(isA<TagInUseException>()),
    );
    expect(await repo.loadDraft(), isNotNull, reason: 'failed commit keeps the draft');
    expect(await repo.itemCount('B-0001'), 1);
  });

  test('discarding a draft keeps reused photos', () async {
    final own1 = await repo.savePhoto(Uint8List.fromList([1]), width: 1, height: 1);
    final shared = await repo.savePhoto(Uint8List.fromList([3]), width: 1, height: 1);
    final draft = InProgressItem(
      batchId: 'B-0001',
      owner: 'u',
      photoIds: [own1, shared, shared, shared, shared],
      photosReused: true,
    );
    await repo.saveDraft(draft);
    await repo.discardDraft(draft);
    expect(await repo.getPhoto(own1), isNull);
    expect(await repo.getPhoto(shared), isNotNull);
    expect(await repo.loadDraft(), isNull);
  });
}
