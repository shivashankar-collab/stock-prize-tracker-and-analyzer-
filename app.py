import datetime as dt
import threading
import tkinter as tk
from tkinter import messagebox

import customtkinter as ctk
import matplotlib.dates as mdates
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import yfinance as yf
from matplotlib.backends.backend_tkagg import FigureCanvasTkAgg
from sklearn.linear_model import LinearRegression

ctk.set_appearance_mode("light")
ctk.set_default_color_theme("blue")


def compute_rsi(series: pd.Series, period: int = 14) -> pd.Series:
    delta = series.diff()
    gain = np.where(delta > 0, delta, 0.0)
    loss = np.where(delta < 0, -delta, 0.0)
    avg_gain = pd.Series(gain, index=series.index).rolling(period).mean()
    avg_loss = pd.Series(loss, index=series.index).rolling(period).mean()
    rs = avg_gain / avg_loss.replace(0, np.nan)
    return 100 - (100 / (1 + rs))


def resolve_symbol(user_input: str):
    query = user_input.strip()
    if not query:
        return None, None

    if " " not in query and len(query) <= 8:
        return query.upper(), None

    try:
        search = yf.Search(query, max_results=10)
        quotes = search.quotes if hasattr(search, "quotes") else []
    except Exception:
        quotes = []

    for item in quotes:
        symbol = str(item.get("symbol", "")).strip().upper()
        quote_type = str(item.get("quoteType", "")).lower()
        if symbol and quote_type in {"equity", "etf"}:
            name = item.get("shortname") or item.get("longname") or query
            return symbol, name

    for item in quotes:
        symbol = str(item.get("symbol", "")).strip().upper()
        if symbol:
            name = item.get("shortname") or item.get("longname") or query
            return symbol, name

    return None, None


def fetch_stock_data(symbol: str, period: str) -> pd.DataFrame:
    data = yf.download(symbol, period=period, auto_adjust=True, progress=False)
    if data.empty:
        return data

    if isinstance(data.columns, pd.MultiIndex):
        data.columns = data.columns.get_level_values(0)

    data = data.rename(columns=str.title)
    data = data[[c for c in ["Open", "High", "Low", "Close", "Volume"] if c in data.columns]].copy()
    data.dropna(inplace=True)

    data["MA20"] = data["Close"].rolling(20).mean()
    data["MA50"] = data["Close"].rolling(50).mean()
    data["DailyReturn"] = data["Close"].pct_change()
    data["Volatility20"] = data["DailyReturn"].rolling(20).std() * np.sqrt(252)
    data["RSI14"] = compute_rsi(data["Close"], 14)
    return data


def linear_forecast(close_series: pd.Series, future_days: int = 30):
    clean = close_series.dropna().reset_index(drop=True)
    if len(clean) < 60:
        return None, None

    x = np.arange(len(clean)).reshape(-1, 1)
    y = clean.values
    model = LinearRegression().fit(x, y)

    future_x = np.arange(len(clean), len(clean) + future_days).reshape(-1, 1)
    preds = model.predict(future_x)
    trend = "Bullish" if preds[-1] > clean.iloc[-1] else "Bearish"
    return preds, trend


class StockAnalyzerApp(ctk.CTk):
    def __init__(self):
        super().__init__()
        self.title("Stock Trend Analyzer")
        self.geometry("1300x850")
        self.minsize(1100, 750)

        self.query_var = tk.StringVar(value="Apple")
        self.period_var = tk.StringVar(value="1y")
        self.forecast_var = tk.IntVar(value=30)
        self.status_var = tk.StringVar(value="Enter company name and click Analyze")

        self._build_ui()

    def _build_ui(self):
        outer = ctk.CTkFrame(self, fg_color="#eef2f7", corner_radius=0)
        outer.pack(fill="both", expand=True)

        header = ctk.CTkFrame(outer, fg_color="#0f172a", corner_radius=0)
        header.pack(fill="x")

        title = ctk.CTkLabel(
            header,
            text="Stock Trend Analyzer",
            font=ctk.CTkFont(size=30, weight="bold"),
            text_color="#f8fafc",
        )
        title.pack(anchor="w", padx=20, pady=(16, 2))

        subtitle = ctk.CTkLabel(
            header,
            text="Track prices, analyze indicators, and forecast trend direction from company name.",
            font=ctk.CTkFont(size=14),
            text_color="#cbd5e1",
        )
        subtitle.pack(anchor="w", padx=20, pady=(0, 16))

        controls = ctk.CTkFrame(outer, fg_color="#ffffff", corner_radius=14)
        controls.pack(fill="x", padx=18, pady=14)

        ctk.CTkLabel(controls, text="Company Name / Symbol", font=ctk.CTkFont(size=14, weight="bold")).grid(
            row=0, column=0, padx=12, pady=(12, 4), sticky="w"
        )
        ctk.CTkLabel(controls, text="History Window", font=ctk.CTkFont(size=14, weight="bold")).grid(
            row=0, column=1, padx=12, pady=(12, 4), sticky="w"
        )
        ctk.CTkLabel(controls, text="Forecast Days", font=ctk.CTkFont(size=14, weight="bold")).grid(
            row=0, column=2, padx=12, pady=(12, 4), sticky="w"
        )

        self.query_entry = ctk.CTkEntry(controls, textvariable=self.query_var, width=360, height=36)
        self.query_entry.grid(row=1, column=0, padx=12, pady=(0, 12), sticky="w")

        period_menu = ctk.CTkOptionMenu(controls, values=["6mo", "1y", "2y", "5y"], variable=self.period_var, width=120)
        period_menu.grid(row=1, column=1, padx=12, pady=(0, 12), sticky="w")

        forecast_frame = ctk.CTkFrame(controls, fg_color="transparent")
        forecast_frame.grid(row=1, column=2, padx=12, pady=(0, 12), sticky="w")
        forecast_slider = ctk.CTkSlider(
            forecast_frame,
            from_=7,
            to=60,
            number_of_steps=53,
            command=lambda v: self.forecast_var.set(int(round(v))),
            width=190,
        )
        forecast_slider.set(self.forecast_var.get())
        forecast_slider.pack(side="left")
        self.forecast_label = ctk.CTkLabel(forecast_frame, text=str(self.forecast_var.get()), width=40)
        self.forecast_label.pack(side="left", padx=(10, 0))

        self.forecast_var.trace_add("write", self._on_forecast_change)

        analyze_btn = ctk.CTkButton(
            controls,
            text="Analyze",
            width=160,
            height=36,
            command=self.run_analysis,
            fg_color="#2563eb",
            hover_color="#1d4ed8",
        )
        analyze_btn.grid(row=1, column=3, padx=12, pady=(0, 12), sticky="w")

        controls.grid_columnconfigure(0, weight=1)

        metrics = ctk.CTkFrame(outer, fg_color="#ffffff", corner_radius=14)
        metrics.pack(fill="x", padx=18, pady=(0, 14))

        self.detected_label = ctk.CTkLabel(metrics, text="Detected: -", font=ctk.CTkFont(size=13, weight="bold"))
        self.detected_label.grid(row=0, column=0, padx=12, pady=(12, 4), sticky="w")

        self.signal_label = ctk.CTkLabel(metrics, text="Signals: -", font=ctk.CTkFont(size=13))
        self.signal_label.grid(row=1, column=0, padx=12, pady=(0, 12), sticky="w")

        metric_row = ctk.CTkFrame(metrics, fg_color="transparent")
        metric_row.grid(row=0, column=1, rowspan=2, padx=12, pady=8, sticky="e")

        self.m_close = self._metric_chip(metric_row, "Latest Close", "-")
        self.m_return = self._metric_chip(metric_row, "Daily Return", "-")
        self.m_vol = self._metric_chip(metric_row, "20D Volatility", "-")
        self.m_rsi = self._metric_chip(metric_row, "RSI(14)", "-")

        for i, chip in enumerate([self.m_close, self.m_return, self.m_vol, self.m_rsi]):
            chip.grid(row=0, column=i, padx=6)

        metrics.grid_columnconfigure(0, weight=1)

        charts = ctk.CTkFrame(outer, fg_color="#ffffff", corner_radius=14)
        charts.pack(fill="both", expand=True, padx=18, pady=(0, 10))

        self.fig, self.axes = plt.subplots(2, 2, figsize=(12, 7), dpi=100)
        self.fig.patch.set_facecolor("#ffffff")
        self.canvas = FigureCanvasTkAgg(self.fig, master=charts)
        self.canvas.get_tk_widget().pack(fill="both", expand=True, padx=8, pady=8)

        footer = ctk.CTkLabel(outer, textvariable=self.status_var, text_color="#475569")
        footer.pack(anchor="w", padx=20, pady=(0, 12))

    def _metric_chip(self, parent, title, value):
        frame = ctk.CTkFrame(parent, fg_color="#f8fafc", corner_radius=10)
        t = ctk.CTkLabel(frame, text=title, text_color="#475569", font=ctk.CTkFont(size=12))
        t.pack(padx=10, pady=(8, 0))
        v = ctk.CTkLabel(frame, text=value, text_color="#0f172a", font=ctk.CTkFont(size=14, weight="bold"))
        v.pack(padx=10, pady=(0, 8))
        frame.value_label = v
        return frame

    def _on_forecast_change(self, *_):
        self.forecast_label.configure(text=str(self.forecast_var.get()))

    def _set_metric(self, chip, value):
        chip.value_label.configure(text=value)

    def run_analysis(self):
        query = self.query_var.get().strip()
        if not query:
            messagebox.showerror("Input Required", "Please enter a company name or stock symbol.")
            return

        self.status_var.set("Resolving company and fetching data...")
        worker = threading.Thread(target=self._analysis_worker, daemon=True)
        worker.start()

    def _analysis_worker(self):
        query = self.query_var.get().strip()
        period = self.period_var.get()
        forecast_days = self.forecast_var.get()

        symbol, company_name = resolve_symbol(query)
        if not symbol:
            self.after(0, lambda: messagebox.showerror("Not Found", "Could not identify this company name/symbol."))
            self.after(0, lambda: self.status_var.set("Failed to identify company"))
            return

        try:
            df = fetch_stock_data(symbol, period)
        except Exception as exc:
            self.after(0, lambda: messagebox.showerror("Data Error", str(exc)))
            self.after(0, lambda: self.status_var.set("Data fetch failed"))
            return

        if df.empty:
            self.after(0, lambda: messagebox.showerror("No Data", "No market data found for the detected symbol."))
            self.after(0, lambda: self.status_var.set("No data returned"))
            return

        preds, trend_bias = linear_forecast(df["Close"], forecast_days)

        self.after(0, lambda: self._render_results(df, symbol, company_name, preds, trend_bias, forecast_days))

    def _render_results(self, df, symbol, company_name, preds, trend_bias, forecast_days):
        latest_close = float(df["Close"].iloc[-1])
        latest_return = float(df["DailyReturn"].iloc[-1] * 100) if pd.notna(df["DailyReturn"].iloc[-1]) else np.nan
        latest_volatility = float(df["Volatility20"].iloc[-1] * 100) if pd.notna(df["Volatility20"].iloc[-1]) else np.nan
        latest_rsi = float(df["RSI14"].iloc[-1]) if pd.notna(df["RSI14"].iloc[-1]) else np.nan

        self.detected_label.configure(text=f"Detected: {symbol}" + (f" ({company_name})" if company_name else ""))

        ma20 = df["MA20"].iloc[-1]
        ma50 = df["MA50"].iloc[-1]
        ma_signal = "Bullish MA" if pd.notna(ma20) and pd.notna(ma50) and ma20 > ma50 else "Bearish/Neutral MA"
        rsi_signal = "Overbought" if latest_rsi >= 70 else "Oversold" if latest_rsi <= 30 else "Neutral RSI"
        trend_text = trend_bias if trend_bias else "Insufficient data"
        self.signal_label.configure(text=f"Signals: {trend_text} | {ma_signal} | {rsi_signal}")

        self._set_metric(self.m_close, f"${latest_close:,.2f}")
        self._set_metric(self.m_return, f"{latest_return:.2f}%" if pd.notna(latest_return) else "N/A")
        self._set_metric(self.m_vol, f"{latest_volatility:.2f}%" if pd.notna(latest_volatility) else "N/A")
        self._set_metric(self.m_rsi, f"{latest_rsi:.2f}" if pd.notna(latest_rsi) else "N/A")

        for ax in self.axes.flat:
            ax.clear()
            ax.grid(alpha=0.2)

        ax_price, ax_volume, ax_rsi, ax_forecast = self.axes.flat

        ax_price.plot(df.index, df["Close"], label="Close", linewidth=2, color="#2563eb")
        ax_price.plot(df.index, df["MA20"], label="MA20", linestyle="--", color="#f97316")
        ax_price.plot(df.index, df["MA50"], label="MA50", linestyle="-.", color="#9333ea")
        ax_price.set_title(f"{symbol} Price Trend")
        ax_price.set_ylabel("USD")
        ax_price.legend(loc="upper left", fontsize=8)

        ax_volume.bar(df.index, df["Volume"], color="#0ea5e9")
        ax_volume.set_title("Trading Volume")
        ax_volume.set_ylabel("Volume")

        ax_rsi.plot(df.index, df["RSI14"], color="#16a34a", linewidth=2)
        ax_rsi.axhline(70, linestyle="--", color="red", linewidth=1)
        ax_rsi.axhline(30, linestyle="--", color="green", linewidth=1)
        ax_rsi.set_title("RSI (14)")
        ax_rsi.set_ylabel("RSI")

        ax_forecast.plot(df.index, df["Close"], label="Historical", color="#1d4ed8", linewidth=2)
        if preds is not None:
            future_dates = pd.bdate_range(start=df.index[-1] + dt.timedelta(days=1), periods=forecast_days)
            ax_forecast.plot(future_dates, preds, label="Forecast", linestyle="--", color="#dc2626", linewidth=2)
        ax_forecast.set_title(f"Next {forecast_days} Days Forecast")
        ax_forecast.set_ylabel("USD")
        ax_forecast.legend(loc="upper left", fontsize=8)

        for ax in self.axes.flat:
            ax.xaxis.set_major_locator(mdates.AutoDateLocator())
            ax.xaxis.set_major_formatter(mdates.DateFormatter("%Y-%m"))
            for label in ax.get_xticklabels():
                label.set_rotation(30)
                label.set_horizontalalignment("right")

        self.fig.tight_layout()
        self.canvas.draw_idle()

        self.status_var.set("Analysis complete")


if __name__ == "__main__":
    app = StockAnalyzerApp()
    app.mainloop()
