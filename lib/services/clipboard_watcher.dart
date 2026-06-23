import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Emits an event whenever the Windows clipboard contents change.
///
/// This runs a single message-only window in a dedicated isolate and registers
/// it as a clipboard format listener (`AddClipboardFormatListener`). Using one
/// watcher for all formats avoids the duplicate window-class registration that
/// happens if several listeners are created in the same process.
Stream<void> watchClipboard() {
  ReceivePort? receivePort;
  SendPort? isolateStopPort;
  StreamSubscription<dynamic>? receivePortSubscription;
  StreamController<void>? controller;

  controller = StreamController<void>.broadcast(
    onListen: () async {
      receivePort = ReceivePort();
      await Isolate.spawn(_watchIsolate, receivePort!.sendPort);
      receivePortSubscription = receivePort!.listen((message) {
        if (message is SendPort) {
          isolateStopPort = message;
        } else if (message == null) {
          controller?.add(null);
        } else if (message is Error) {
          receivePortSubscription?.cancel();
          receivePort?.close();
          controller?.addError(message);
          controller?.close();
        }
      });
    },
    onCancel: () async {
      isolateStopPort?.send(null);
      await Future.delayed(const Duration(milliseconds: 5));
      await receivePortSubscription?.cancel();
      receivePort?.close();
      await controller?.close();
    },
  );

  return controller.stream;
}

Future<void> _watchIsolate(SendPort mainSendPort) async {
  final stopPort = ReceivePort();
  mainSendPort.send(stopPort.sendPort);

  final hInstance = GetModuleHandle(nullptr);
  final className = 'ClipSyncWatcherWindow'.toNativeUtf16();

  int wndProc(int hWnd, int msg, int wParam, int lParam) {
    if (msg == WM_CLIPBOARDUPDATE) {
      mainSendPort.send(null);
    }
    return DefWindowProc(hWnd, msg, wParam, lParam);
  }

  final nativeCallable = NativeCallable<WNDPROC>.isolateLocal(
    wndProc,
    exceptionalReturn: 0,
  );

  final wndClass = calloc<WNDCLASS>();
  wndClass.ref
    ..lpfnWndProc = nativeCallable.nativeFunction
    ..hInstance = hInstance
    ..lpszClassName = className;

  if (RegisterClass(wndClass) == 0) {
    stopPort.close();
    nativeCallable.close();
    free(wndClass);
    free(className);
    final error = StateError('Failed to register clipboard window class.');
    mainSendPort.send(error);
    return;
  }

  final hWnd = CreateWindowEx(0, className, className, 0, 0, 0, 0, 0,
      HWND_MESSAGE, 0, hInstance, nullptr);
  if (hWnd == 0) {
    stopPort.close();
    nativeCallable.close();
    UnregisterClass(className, hInstance);
    free(wndClass);
    free(className);
    final error = StateError('Failed to create clipboard window.');
    mainSendPort.send(error);
    return;
  }

  if (AddClipboardFormatListener(hWnd) == FALSE) {
    stopPort.close();
    nativeCallable.close();
    DestroyWindow(hWnd);
    UnregisterClass(className, hInstance);
    free(wndClass);
    free(className);
    final error = StateError('Failed to add clipboard format listener.');
    mainSendPort.send(error);
    return;
  }

  var isRunning = true;
  StreamSubscription<dynamic>? stopPortSubscription;
  stopPortSubscription = stopPort.listen((message) async {
    await stopPortSubscription?.cancel();
    stopPort.close();
    isRunning = false;
  });

  final msg = calloc<MSG>();
  while (isRunning) {
    while (PeekMessage(msg, hWnd, 0, 0, PM_REMOVE) != 0) {
      TranslateMessage(msg);
      DispatchMessage(msg);
    }
    await Future.delayed(Duration.zero);
  }

  RemoveClipboardFormatListener(hWnd);
  DestroyWindow(hWnd);
  UnregisterClass(className, hInstance);
  free(className);
  free(wndClass);
  free(msg);
  nativeCallable.close();
}
