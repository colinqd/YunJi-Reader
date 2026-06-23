import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'native_runtime.dart';

final class BitmapInfo extends Struct {
  @Uint32()
  external int width;

  @Uint32()
  external int height;

  @Uint32()
  external int stride;

  @Uint32()
  external int pixelFormat;

  @Uint64()
  external int dataPtr;

  @Uint32()
  external int dataLen;
}

final class PcmAudio extends Struct {
  @Uint32()
  external int sampleRate;

  @Uint16()
  external int channels;

  @Uint16()
  external int bitDepth;

  @Uint32()
  external int totalSamples;

  @Uint64()
  external int dataPtr;

  @Uint32()
  external int dataLen;
}

typedef _GetLastErrorC = Pointer<Utf8> Function();
typedef _GetLastErrorDart = Pointer<Utf8> Function();

typedef _FreeStringC = Void Function(Pointer<Utf8>);
typedef _FreeStringDart = void Function(Pointer<Utf8>);

typedef _PdfOpenC = Pointer<Void> Function(Pointer<Utf8>);
typedef _PdfOpenDart = Pointer<Void> Function(Pointer<Utf8>);

typedef _PdfPageCountC = Int32 Function(Pointer<Void>);
typedef _PdfPageCountDart = int Function(Pointer<Void>);

typedef _PdfRenderPageC = Int32 Function(
    Pointer<Void>, Uint32, Float, Pointer<BitmapInfo>);
typedef _PdfRenderPageDart = int Function(
    Pointer<Void>, int, double, Pointer<BitmapInfo>);

typedef _PdfGetPageTextC = Pointer<Utf8> Function(Pointer<Void>, Uint32);
typedef _PdfGetPageTextDart = Pointer<Utf8> Function(Pointer<Void>, int);

typedef _PdfGetAllTextC = Pointer<Utf8> Function(Pointer<Void>);
typedef _PdfGetAllTextDart = Pointer<Utf8> Function(Pointer<Void>);

typedef _PdfCloseC = Int32 Function(Pointer<Void>);
typedef _PdfCloseDart = int Function(Pointer<Void>);

typedef _PdfFreeBitmapC = Int32 Function(Pointer<Uint8>, Uint32);
typedef _PdfFreeBitmapDart = int Function(Pointer<Uint8>, int);

typedef _OcrInitC = Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _OcrInitDart = Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>);

typedef _OcrRecognizeC = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<BitmapInfo>, Pointer<Utf8>);
typedef _OcrRecognizeDart = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<BitmapInfo>, Pointer<Utf8>);

typedef _OcrRecognizeBatchC = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<BitmapInfo>, Int32, Pointer<Utf8>);
typedef _OcrRecognizeBatchDart = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<BitmapInfo>, int, Pointer<Utf8>);

typedef _OcrCloseC = Int32 Function(Pointer<Void>);
typedef _OcrCloseDart = int Function(Pointer<Void>);

typedef _TtsInitC = Pointer<Void> Function(Pointer<Utf8>);
typedef _TtsInitDart = Pointer<Void> Function(Pointer<Utf8>);

typedef _TtsListVoicesC = Pointer<Utf8> Function(Pointer<Void>);
typedef _TtsListVoicesDart = Pointer<Utf8> Function(Pointer<Void>);

typedef _TtsUpdateConfigC = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _TtsUpdateConfigDart = int Function(Pointer<Void>, Pointer<Utf8>);

typedef _TtsSynthesizeC = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<PcmAudio>);
typedef _TtsSynthesizeDart = int Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<PcmAudio>);

typedef _TtsFreeAudioC = Int32 Function(Pointer<Uint8>, Uint32);
typedef _TtsFreeAudioDart = int Function(Pointer<Uint8>, int);

typedef _TtsCloseC = Int32 Function(Pointer<Void>);
typedef _TtsCloseDart = int Function(Pointer<Void>);

typedef _DocCreateC = Pointer<Void> Function();
typedef _DocCreateDart = Pointer<Void> Function();

typedef _DocDetectFormatC = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _DocDetectFormatDart = int Function(Pointer<Void>, Pointer<Utf8>);

typedef _DocParseC = Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>);
typedef _DocParseDart = Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>);

typedef _DocMetadataOnlyC = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<Utf8>);
typedef _DocMetadataOnlyDart = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<Utf8>);

typedef _DocExtractCoverC = Int32 Function(Pointer<Void>, Pointer<Utf8>,
    Pointer<Pointer<Uint8>>, Pointer<Uint32>, Pointer<Pointer<Utf8>>);
typedef _DocExtractCoverDart = int Function(Pointer<Void>, Pointer<Utf8>,
    Pointer<Pointer<Uint8>>, Pointer<Uint32>, Pointer<Pointer<Utf8>>);

typedef _DocFreeCoverC = Int32 Function(
    Pointer<Uint8>, Uint32, Pointer<Utf8>);
typedef _DocFreeCoverDart = int Function(
    Pointer<Uint8>, int, Pointer<Utf8>);

typedef _DocCloseC = Int32 Function(Pointer<Void>);
typedef _DocCloseDart = int Function(Pointer<Void>);

typedef _SearchCreateIndexC = Pointer<Void> Function(Pointer<Utf8>);
typedef _SearchCreateIndexDart = Pointer<Void> Function(Pointer<Utf8>);

typedef _SearchOpenIndexC = Pointer<Void> Function(Pointer<Utf8>);
typedef _SearchOpenIndexDart = Pointer<Void> Function(Pointer<Utf8>);

typedef _SearchAddDocumentC = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>);
typedef _SearchAddDocumentDart = int Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>);

typedef _SearchAddDocumentsBatchC = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Int32>);
typedef _SearchAddDocumentsBatchDart = int Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Int32>);

typedef _SearchQueryC = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<Utf8>, Int32, Int32);
typedef _SearchQueryDart = Pointer<Utf8> Function(
    Pointer<Void>, Pointer<Utf8>, int, int);

typedef _SearchDeleteDocumentC = Int32 Function(
    Pointer<Void>, Pointer<Utf8>);
typedef _SearchDeleteDocumentDart = int Function(
    Pointer<Void>, Pointer<Utf8>);

typedef _SearchCompactC = Int32 Function(Pointer<Void>);
typedef _SearchCompactDart = int Function(Pointer<Void>);

typedef _SearchCloseC = Int32 Function(Pointer<Void>);
typedef _SearchCloseDart = int Function(Pointer<Void>);

class NativeFunctionTable {
  final DynamicLibrary _lib;
  // ignore: unused_field
  final NativeRuntime _runtime;

  NativeFunctionTable(this._runtime) : _lib = NativeRuntime.lib;

  late final Pointer<Utf8> Function() getLastError = _lib
      .lookupFunction<_GetLastErrorC, _GetLastErrorDart>('nc_get_last_error');

  late final void Function(Pointer<Utf8>) freeString = _lib
      .lookupFunction<_FreeStringC, _FreeStringDart>('nc_free_string');

  late final Pointer<Void> Function(Pointer<Utf8>) pdfOpen =
      _lib.lookupFunction<_PdfOpenC, _PdfOpenDart>('nc_pdf_open');

  late final int Function(Pointer<Void>) pdfPageCount =
      _lib.lookupFunction<_PdfPageCountC, _PdfPageCountDart>(
          'nc_pdf_page_count');

  late final int Function(Pointer<Void>, int, double, Pointer<BitmapInfo>)
      pdfRenderPage = _lib
          .lookupFunction<_PdfRenderPageC, _PdfRenderPageDart>(
              'nc_pdf_render_page');

  late final Pointer<Utf8> Function(Pointer<Void>, int) pdfGetPageText = _lib
      .lookupFunction<_PdfGetPageTextC, _PdfGetPageTextDart>(
          'nc_pdf_get_page_text');

  late final Pointer<Utf8> Function(Pointer<Void>) pdfGetAllText = _lib
      .lookupFunction<_PdfGetAllTextC, _PdfGetAllTextDart>(
          'nc_pdf_get_all_text');

  late final int Function(Pointer<Void>) pdfClose =
      _lib.lookupFunction<_PdfCloseC, _PdfCloseDart>('nc_pdf_close');

  late final int Function(Pointer<Uint8>, int) pdfFreeBitmap =
      _lib.lookupFunction<_PdfFreeBitmapC, _PdfFreeBitmapDart>(
          'nc_pdf_free_bitmap');

  late final Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>) ocrInit =
      _lib.lookupFunction<_OcrInitC, _OcrInitDart>('nc_ocr_init');

  late final Pointer<Utf8> Function(
          Pointer<Void>, Pointer<BitmapInfo>, Pointer<Utf8>) ocrRecognize = _lib
      .lookupFunction<_OcrRecognizeC, _OcrRecognizeDart>('nc_ocr_recognize');

  late final Pointer<Utf8> Function(
          Pointer<Void>, Pointer<BitmapInfo>, int, Pointer<Utf8>)
      ocrRecognizeBatch = _lib.lookupFunction<_OcrRecognizeBatchC,
          _OcrRecognizeBatchDart>('nc_ocr_recognize_batch');

  late final int Function(Pointer<Void>) ocrClose =
      _lib.lookupFunction<_OcrCloseC, _OcrCloseDart>('nc_ocr_close');

  late final Pointer<Void> Function(Pointer<Utf8>) ttsInit =
      _lib.lookupFunction<_TtsInitC, _TtsInitDart>('nc_tts_init');

  late final Pointer<Utf8> Function(Pointer<Void>) ttsListVoices =
      _lib.lookupFunction<_TtsListVoicesC, _TtsListVoicesDart>(
          'nc_tts_list_voices');

  late final int Function(Pointer<Void>, Pointer<Utf8>) ttsUpdateConfig = _lib
      .lookupFunction<_TtsUpdateConfigC, _TtsUpdateConfigDart>(
          'nc_tts_update_config');

  late final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<PcmAudio>)
      ttsSynthesize = _lib
          .lookupFunction<_TtsSynthesizeC, _TtsSynthesizeDart>(
              'nc_tts_synthesize');

  late final int Function(Pointer<Uint8>, int) ttsFreeAudio =
      _lib.lookupFunction<_TtsFreeAudioC, _TtsFreeAudioDart>(
          'nc_tts_free_audio');

  late final int Function(Pointer<Void>) ttsClose =
      _lib.lookupFunction<_TtsCloseC, _TtsCloseDart>('nc_tts_close');

  late final Pointer<Void> Function() docCreate =
      _lib.lookupFunction<_DocCreateC, _DocCreateDart>('nc_doc_create');

  late final int Function(Pointer<Void>, Pointer<Utf8>) docDetectFormat = _lib
      .lookupFunction<_DocDetectFormatC, _DocDetectFormatDart>(
          'nc_doc_detect_format');

  late final Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>) docParse =
      _lib.lookupFunction<_DocParseC, _DocParseDart>('nc_doc_parse');

  late final Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>)
      docMetadataOnly = _lib
          .lookupFunction<_DocMetadataOnlyC, _DocMetadataOnlyDart>(
              'nc_doc_metadata_only');

  late final int Function(Pointer<Void>, Pointer<Utf8>,
          Pointer<Pointer<Uint8>>, Pointer<Uint32>, Pointer<Pointer<Utf8>>)
      docExtractCover = _lib
          .lookupFunction<_DocExtractCoverC, _DocExtractCoverDart>(
              'nc_doc_extract_cover');

  late final int Function(Pointer<Uint8>, int, Pointer<Utf8>) docFreeCover =
      _lib.lookupFunction<_DocFreeCoverC, _DocFreeCoverDart>(
          'nc_doc_free_cover');

  late final int Function(Pointer<Void>) docClose =
      _lib.lookupFunction<_DocCloseC, _DocCloseDart>('nc_doc_close');

  late final Pointer<Void> Function(Pointer<Utf8>) searchCreateIndex = _lib
      .lookupFunction<_SearchCreateIndexC, _SearchCreateIndexDart>(
          'nc_search_create_index');

  late final Pointer<Void> Function(Pointer<Utf8>) searchOpenIndex = _lib
      .lookupFunction<_SearchOpenIndexC, _SearchOpenIndexDart>(
          'nc_search_open_index');

  late final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>,
          Pointer<Utf8>, Pointer<Utf8>) searchAddDocument = _lib
      .lookupFunction<_SearchAddDocumentC, _SearchAddDocumentDart>(
          'nc_search_add_document');

  late final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Int32>)
      searchAddDocumentsBatch = _lib.lookupFunction<_SearchAddDocumentsBatchC,
          _SearchAddDocumentsBatchDart>('nc_search_add_documents_batch');

  late final Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>, int, int)
      searchQuery = _lib.lookupFunction<_SearchQueryC, _SearchQueryDart>(
          'nc_search_query');

  late final int Function(Pointer<Void>, Pointer<Utf8>) searchDeleteDocument =
      _lib.lookupFunction<_SearchDeleteDocumentC, _SearchDeleteDocumentDart>(
          'nc_search_delete_document');

  late final int Function(Pointer<Void>) searchCompact =
      _lib.lookupFunction<_SearchCompactC, _SearchCompactDart>(
          'nc_search_compact');

  late final int Function(Pointer<Void>) searchClose =
      _lib.lookupFunction<_SearchCloseC, _SearchCloseDart>('nc_search_close');

  String? takeLastError() {
    final ptr = getLastError();
    if (ptr == nullptr) return null;
    final msg = ptr.toDartString();
    freeString(ptr);
    return msg;
  }

  Never throwLastError(String prefix) {
    final msg = takeLastError();
    throw NativeException('$prefix: ${msg ?? "unknown error"}');
  }

  void checkError(int code, String prefix) {
    if (code != 0) {
      throwLastError(prefix);
    }
  }
}

class NativeException implements Exception {
  final String message;
  NativeException(this.message);

  @override
  String toString() => 'NativeException: $message';
}

Uint8List? bitmapToUint8List(BitmapInfo info) {
  if (info.dataPtr == 0 || info.dataLen == 0) return null;
  final ptr = Pointer<Uint8>.fromAddress(info.dataPtr);
  return ptr.asTypedList(info.dataLen);
}

Uint8List? pcmToUint8List(PcmAudio audio) {
  if (audio.dataPtr == 0 || audio.dataLen == 0) return null;
  final ptr = Pointer<Uint8>.fromAddress(audio.dataPtr);
  return ptr.asTypedList(audio.dataLen);
}