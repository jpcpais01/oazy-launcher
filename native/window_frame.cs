// Shared by the four WebView2 hosts. Compiled with the Windows .NET Framework compiler.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

abstract class OazyWindowFrame : Form
{
	const int WM_GETMINMAXINFO = 0x24, WM_NCCALCSIZE = 0x83, WM_NCHITTEST = 0x84, WM_DPICHANGED = 0x2E0, WM_NCLBUTTONDOWN = 0xA1;
	const int HTCLIENT = 1, HTCAPTION = 2, HTTOP = 12, HTTOPLEFT = 13, HTTOPRIGHT = 14;
	const uint FrameFlags = 0x0004 | 0x0010 | 0x0020 | 0x0200; // keep Z, no activation, frame changed, keep owner Z
	protected bool glass, zoomed, fullscreen, preFullZoom;
	bool changing, pending, restored;
	Rectangle normal;
	Size minDip;
	Timer dragWatch;
	Point dragStart;
	public bool Maximized { get { return zoomed; } }
	bool Flush { get { return zoomed || fullscreen; } }
	protected Rectangle NormalBounds { get { return normal; } }
	public float Scale_ { get { return Math.Max(1f, Win.GetDpiForWindow(Handle) / 96f); } }
	protected abstract void UpdateContent(bool minimized);

	static class Win
	{
		[StructLayout(LayoutKind.Sequential)]
		public struct RECT { public int Left, Top, Right, Bottom; }

		[StructLayout(LayoutKind.Sequential)]
		public struct MARGINS { public int Left, Right, Top, Bottom; }

		[StructLayout(LayoutKind.Sequential)]
		public struct MINMAXINFO { public Point Reserved, MaxSize, MaxPosition, MinTrackSize, MaxTrackSize; }

		[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int value, int size);
		[DllImport("dwmapi.dll")] public static extern int DwmExtendFrameIntoClientArea(IntPtr h, ref MARGINS m);
		[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
		[DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
		[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SetProp(IntPtr h, string name, IntPtr value);
		[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
		[DllImport("user32.dll")] public static extern bool ReleaseCapture();
		[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
		[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
		[DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
		[DllImport("user32.dll")] public static extern int GetSystemMetricsForDpi(int index, uint dpi);
		[DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] public static extern IntPtr GetWindowLongPtr(IntPtr h, int index);
		[DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] public static extern IntPtr SetWindowLongPtr(IntPtr h, int index, IntPtr value);
		[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
	}

	protected static float DpiScale()
	{
		using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) return Math.Max(1f, g.DpiX / 96f);
	}

	void SetMinimum(float scale, Rectangle work)
	{
		MinimumSize = new Size(Math.Min(work.Width, (int)(minDip.Width * scale)), Math.Min(work.Height, (int)(minDip.Height * scale)));
	}

	// Keep the title reachable after a monitor is removed or a window cascade runs off screen.
	static Rectangle Fit(Rectangle r, Rectangle work, Size minimum)
	{
		r.Width = Math.Min(work.Width, Math.Max(r.Width, minimum.Width));
		r.Height = Math.Min(work.Height, Math.Max(r.Height, minimum.Height));
		r.X = Math.Max(work.Left, Math.Min(r.X, work.Right - r.Width));
		r.Y = Math.Max(work.Top, Math.Min(r.Y, work.Bottom - r.Height));
		return r;
	}

	protected void SetInitialBounds(Rectangle r, bool maximized, Size minimum, float scale)
	{
		minDip = minimum;
		Rectangle work = Screen.FromRectangle(r).WorkingArea;
		SetMinimum(scale, work);
		normal = Fit(r, work, MinimumSize);
		zoomed = maximized;
		Bounds = zoomed ? work : normal;
	}

	protected override CreateParams CreateParams
	{
		get
		{
			CreateParams cp = base.CreateParams;
			cp.Style &= ~0x00C00000; // WS_CAPTION
			cp.Style |= 0x00040000 | 0x00080000 | 0x00020000 | 0x00010000;
			return cp;
		}
	}

	protected override void OnHandleCreated(EventArgs e)
	{
		base.OnHandleCreated(e);
		Win.SetProp(Handle, "OazyGlass", new IntPtr(1));
		int dark = 1, acrylic = 3, mica = 1;
		Win.DwmSetWindowAttribute(Handle, 20, ref dark, 4);
		glass = Win.DwmSetWindowAttribute(Handle, 38, ref acrylic, 4) == 0 ||
			Win.DwmSetWindowAttribute(Handle, 1029, ref mica, 4) == 0;
		if (!glass) BackColor = Color.FromArgb(10, 18, 24);
		RefreshFrame(null);
	}

	protected override void OnShown(EventArgs e)
	{
		base.OnShown(e);
		SetMinimum(Scale_, Screen.FromHandle(Handle).WorkingArea);
		RefreshFrame(null);
	}

	// Recalculate the client rectangle in the same operation as the move. A fake
	// resize here used to expose the backdrop and resize each WebView twice.
	void RefreshFrame(Rectangle? target)
	{
		if (!IsHandleCreated || WindowState == FormWindowState.Minimized) return;
		bool was = changing;
		changing = true;
		try
		{
			Win.SetProp(Handle, "OazyMax", zoomed ? new IntPtr(1) : IntPtr.Zero);
			int corner = Flush ? 1 : 2, border = Flush || glass ? -2 : -1, caption = -1;
			Win.DwmSetWindowAttribute(Handle, 33, ref corner, 4);
			Win.DwmSetWindowAttribute(Handle, 34, ref border, 4);
			Win.DwmSetWindowAttribute(Handle, 35, ref caption, 4);
			long style = Win.GetWindowLongPtr(Handle, -16).ToInt64();
			if ((style & 0x00C00000) != 0) Win.SetWindowLongPtr(Handle, -16, new IntPtr(style & ~0x00C00000L));
			if (glass)
			{
				Win.MARGINS margins = new Win.MARGINS { Left = -1, Right = -1, Top = -1, Bottom = -1 };
				Win.DwmExtendFrameIntoClientArea(Handle, ref margins);
			}
			Rectangle r = target.GetValueOrDefault();
			Win.SetWindowPos(Handle, IntPtr.Zero, r.X, r.Y, r.Width, r.Height, FrameFlags | (target.HasValue ? 0u : 3u));
			Invalidate(true);
		}
		finally { changing = was; }
	}

	Rectangle Target(Screen screen)
	{
		if (fullscreen) return screen.Bounds;
		return zoomed ? screen.WorkingArea : Fit(normal, screen.WorkingArea, MinimumSize);
	}

	// The shell uses OazyMax to dock beneath an ordinary, borderless window
	// covering exactly the work area. A real Windows maximize adds invisible borders.
	void Transition(bool maximize, bool full, Rectangle? dragTo)
	{
		if (!IsHandleCreated || changing || WindowState == FormWindowState.Minimized) return;
		Screen screen = Screen.FromHandle(Handle);
		changing = true;
		try
		{
			if (!Flush && WindowState == FormWindowState.Normal) normal = Bounds;
			if (WindowState != FormWindowState.Normal) WindowState = FormWindowState.Normal;
			zoomed = maximize;
			fullscreen = full;
			RefreshFrame(dragTo ?? Target(screen));
			if (!Flush) normal = Bounds;
		}
		finally { changing = false; }
		UpdateContent(false);
	}

	public void SetMaximized(bool on)
	{
		if (!fullscreen && (on != zoomed || WindowState == FormWindowState.Maximized))
			Transition(on, false, null);
	}

	protected void SetFullscreen(bool on)
	{
		if (on == fullscreen) return;
		if (on) preFullZoom = zoomed;
		Transition(!on && preFullZoom, on, null);
	}

	// Win+arrows, snap layouts and minimize/restore can deliver several intermediate
	// sizes. Read the final state once, after Windows has completed the operation.
	void Reconcile()
	{
		if (pending || changing || !IsHandleCreated) return;
		pending = true;
		BeginInvoke((Action)delegate
		{
			pending = false;
			if (!IsHandleCreated || changing || WindowState == FormWindowState.Minimized) return;
			bool fromMin = restored;
			restored = false;
			if (WindowState == FormWindowState.Maximized)
			{
				Transition(!fullscreen, fullscreen, null);
				return;
			}
			Screen screen = Screen.FromHandle(Handle);
			if (fromMin || fullscreen)
				RefreshFrame(Flush ? (Rectangle?)Target(screen) : null);
			else if (zoomed && Bounds != screen.WorkingArea)
			{
				zoomed = false;
				RefreshFrame(null);
			}
			if (!Flush) normal = Bounds;
			UpdateContent(false);
		});
	}

	void TrackBounds()
	{
		if (changing || !IsHandleCreated || WindowState == FormWindowState.Minimized) return;
		if (restored || WindowState == FormWindowState.Maximized || Win.IsZoomed(Handle) || Flush)
			Reconcile();
		else normal = Bounds;
	}

	protected override void OnLocationChanged(EventArgs e)
	{
		base.OnLocationChanged(e);
		TrackBounds();
	}

	protected override void OnResize(EventArgs e)
	{
		base.OnResize(e);
		if (changing || !IsHandleCreated) return;
		bool min = WindowState == FormWindowState.Minimized;
		if (min)
		{
			restored = true;
			StopDrag();
		}
		TrackBounds();
		if (min || !pending) UpdateContent(min);
	}

	protected override void WndProc(ref Message m)
	{
		switch (m.Msg)
		{
			case WM_NCCALCSIZE:
				// Both forms of this message start with RECT. Let Windows reserve
				// its side/bottom resize borders, but never a caption above the view.
				int top = Marshal.ReadInt32(m.LParam, 4);
				if (Win.IsZoomed(m.HWnd))
				{
					Rectangle w = Screen.FromHandle(m.HWnd).WorkingArea;
					Win.RECT rect = new Win.RECT { Left = w.Left, Top = w.Top, Right = w.Right, Bottom = w.Bottom };
					Marshal.StructureToPtr(rect, m.LParam, false);
				}
				else if (!Flush)
				{
					base.WndProc(ref m);
					Marshal.WriteInt32(m.LParam, 4, top);
				}
				m.Result = IntPtr.Zero;
				return;
			case WM_NCHITTEST:
				base.WndProc(ref m);
				int hit = m.Result.ToInt32();
				if (Flush && hit >= 10 && hit <= 17) m.Result = new IntPtr(HTCLIENT);
				else if (!Flush && hit == HTCLIENT)
				{
					Point pt = PointToClient(new Point((short)m.LParam.ToInt64(), (short)(m.LParam.ToInt64() >> 16)));
					if (pt.Y < 4 * Scale_) m.Result = new IntPtr(TopHit(pt));
				}
				return;
			case WM_GETMINMAXINFO:
				base.WndProc(ref m);
				{
					Screen monitor = Screen.FromHandle(m.HWnd);
					uint dpi = Win.GetDpiForWindow(m.HWnd);
					int fx = Win.GetSystemMetricsForDpi(32, dpi) + Win.GetSystemMetricsForDpi(92, dpi);
					int fy = Win.GetSystemMetricsForDpi(33, dpi) + Win.GetSystemMetricsForDpi(92, dpi);
					Win.MINMAXINFO mm = (Win.MINMAXINFO)Marshal.PtrToStructure(m.LParam, typeof(Win.MINMAXINFO));
					Rectangle wa = monitor.WorkingArea, mon = monitor.Bounds;
					mm.MaxPosition = new Point(wa.Left - mon.Left - fx, wa.Top - mon.Top - fy);
					mm.MaxSize = new Point(wa.Width + fx * 2, wa.Height + fy * 2);
					Marshal.StructureToPtr(mm, m.LParam, false);
				}
				return;
			case WM_DPICHANGED:
				Win.RECT r = (Win.RECT)Marshal.PtrToStructure(m.LParam, typeof(Win.RECT));
				Rectangle suggested = Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);
				Screen dest = Screen.FromRectangle(suggested);
				bool was = changing;
				changing = true;
				try
				{
					SetMinimum((m.WParam.ToInt64() & 0xFFFF) / 96f, dest.WorkingArea);
					RefreshFrame(Flush ? Target(dest) : suggested);
					if (!Flush && WindowState == FormWindowState.Normal) normal = Bounds;
				}
				finally { changing = was; }
				if (!was) UpdateContent(WindowState == FormWindowState.Minimized);
				m.Result = IntPtr.Zero;
				return;
			case 0x112: // WM_SYSCOMMAND
				int sc = (int)(m.WParam.ToInt64() & 0xFFF0);
				bool mouse = (m.WParam.ToInt64() & 15) == HTCAPTION;
				if (Win.IsIconic(Handle)) break;
				if (fullscreen && (sc == 0xF030 || sc == 0xF010 || sc == 0xF000)) return;
				if (sc == 0xF030) { SetMaximized(!mouse || !zoomed); return; }
				if (sc == 0xF120 && zoomed) { SetMaximized(false); return; }
				if (sc == 0xF010 && mouse && zoomed) { WatchDrag(); return; }
				break;
			case 0x1A: // WM_SETTINGCHANGE, SPI_SETWORKAREA
			case 0x7E: // WM_DISPLAYCHANGE
				base.WndProc(ref m);
				if ((m.Msg == 0x7E || m.WParam.ToInt64() == 0x2F) && Flush && !changing && !Win.IsIconic(m.HWnd))
				{
					RefreshFrame(Target(Screen.FromHandle(m.HWnd)));
					UpdateContent(false);
				}
				return;
			case 0x86: // WM_NCACTIVATE: do not paint a native caption over the glass.
				m.LParam = new IntPtr(-1);
				break;
			case 0x6: // WM_ACTIVATE
				if ((m.WParam.ToInt64() & 0xFFFF) == 0) StopDrag();
				break;
		}
		base.WndProc(ref m);
	}

	public void BringUp()
	{
		if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
		Win.SetForegroundWindow(Handle);
		Activate();
	}

	protected bool Foreground { get { return IsHandleCreated && Win.GetForegroundWindow() == Handle; } }

	int TopHit(Point pt)
	{
		int corner = (int)Math.Round(12 * Scale_);
		return pt.X < corner ? HTTOPLEFT : (pt.X >= ClientSize.Width - corner ? HTTOPRIGHT : HTTOP);
	}

	bool CanDrag()
	{
		return Foreground && !fullscreen && WindowState == FormWindowState.Normal && (Control.MouseButtons & MouseButtons.Left) != 0;
	}

	// Do not enter the native move/size loop inside a WebView2 callback. Check
	// the pointer here too, so page messages alone cannot initiate a resize.
	protected void BeginTopResize()
	{
		if (!CanDrag() || Flush) return;
		Point pt = PointToClient(Cursor.Position);
		if (!ClientRectangle.Contains(pt) || pt.Y >= 6 * Scale_) return;
		SendMouse(TopHit(pt));
	}

	protected void BeginDrag()
	{
		if (!CanDrag()) return;
		if (zoomed) WatchDrag();
		else SendMouse(HTCAPTION);
	}

	void SendMouse(int hit)
	{
		BeginInvoke((Action)delegate
		{
			if (!CanDrag() || zoomed) return;
			Point p = Cursor.Position;
			Win.ReleaseCapture();
			Win.SendMessage(Handle, WM_NCLBUTTONDOWN, new IntPtr(hit), new IntPtr((p.Y << 16) | (p.X & 0xffff)));
		});
	}

	void StopDrag()
	{
		if (dragWatch != null) dragWatch.Stop();
	}

	void WatchDrag()
	{
		if (dragWatch == null)
		{
			dragWatch = new Timer { Interval = 15 };
			dragWatch.Tick += delegate
			{
				if (!CanDrag() || !zoomed) { StopDrag(); return; }
				Point p = Cursor.Position;
				int slop = (int)Math.Round(6 * Scale_);
				if (Math.Abs(p.X - dragStart.X) < slop && Math.Abs(p.Y - dragStart.Y) < slop) return;
				StopDrag();
				Rectangle r = Fit(normal, Screen.FromPoint(p).WorkingArea, MinimumSize);
				double anchor = Math.Max(0, Math.Min(1, (double)(dragStart.X - Left) / Math.Max(1, Width)));
				r.X = p.X - (int)(r.Width * anchor);
				r.Y = Math.Max(Screen.FromPoint(p).WorkingArea.Top, p.Y - (dragStart.Y - Top));
				Transition(false, false, r);
				SendMouse(HTCAPTION);
			};
		}
		dragStart = Cursor.Position;
		dragWatch.Start();
	}

	// Windows self-tests. Geometry alone misses a composited stripe, and a
	// sample starting eight pixels down misses the entire affected area.
	public bool TestCaption(string dir, string shot, Action<string> log)
	{
		try
		{
			using (Bitmap bmp = new Bitmap(System.IO.Path.Combine(dir, shot)))
			{
				int depth = (int)Math.Round(12 * Scale_);
				int[] peaks = new int[7];
				for (int i = 0; i < peaks.Length; i++)
				{
					int x = bmp.Width * (45 + i * 4) / 100;
					Color reference = bmp.GetPixel(x, depth);
					for (int y = 0; y < depth; y++)
					{
						Color c = bmp.GetPixel(x, y);
						int delta = Math.Abs(c.R - reference.R) + Math.Abs(c.G - reference.G) + Math.Abs(c.B - reference.B);
						peaks[i] = Math.Max(peaks[i], delta);
					}
				}
				Array.Sort(peaks); // Ignore isolated icons, text or the mouse.
				log(shot + " top-edge difference " + peaks[3]);
				return peaks[3] < 30;
			}
		}
		catch (Exception e) { log("title check failed: " + e.Message); return false; }
	}

	protected override void Dispose(bool disposing)
	{
		if (disposing && dragWatch != null) { dragWatch.Dispose(); dragWatch = null; }
		base.Dispose(disposing);
	}
}
