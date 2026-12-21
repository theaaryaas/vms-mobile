import 'dart:io';

/// Best-effort OS popups without native plugin toolchains (ATL).
Future<void> showOsNotification(String title, String body) async {
  try {
    if (Platform.isWindows) {
      final t = title.replaceAll("'", "''");
      final b = body.replaceAll("'", "''");
      await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        "New-Item -Path 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Notifications' -ErrorAction SilentlyContinue | Out-Null; "
            "[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > \$null; "
            "\$xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02); "
            "\$nodes = \$xml.GetElementsByTagName('text'); \$nodes.Item(0).AppendChild(\$xml.CreateTextNode('$t')) | Out-Null; "
            "\$nodes.Item(1).AppendChild(\$xml.CreateTextNode('$b')) | Out-Null; "
            "\$toast = [Windows.UI.Notifications.ToastNotification]::new(\$xml); "
            "[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('BitVivid VMS').Show(\$toast);",
      ]);
      return;
    }
    if (Platform.isLinux) {
      await Process.run('notify-send', [title, body]);
      return;
    }
    if (Platform.isMacOS) {
      await Process.run('osascript', [
        '-e',
        'display notification "${body.replaceAll('"', r'\"')}" with title "${title.replaceAll('"', r'\"')}"',
      ]);
    }
  } catch (_) {}
}
