# Stock Trend Analyzer (Flutter)

This project now includes an attractive and interactive Flutter dashboard.

## Folder
- `flutter_stock_dashboard/` -> Flutter app source

## Run (PowerShell)
```powershell
cd C:\Users\Admin\PycharmProjects\PythonProject1\flutter_stock_dashboard
flutter pub get
flutter run -d chrome
```

If this is your first Flutter run in this folder, initialize platform files once:
```powershell
cd C:\Users\Admin\PycharmProjects\PythonProject1\flutter_stock_dashboard
flutter create --platforms=web,windows .
```

## Features
- Company-name input with automatic symbol detection
- Interactive price, MA20, MA50 chart
- Interactive trading volume chart
- RSI chart with 30/70 reference levels
- Next-N-day forecast chart (linear regression)
- Metric cards and signal summary

Note: Educational analysis only, not financial advice.
