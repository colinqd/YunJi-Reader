using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

public static class YunjiIcon
{
    public static void Main(string[] args)
    {
        string baseDir = args.Length > 0 ? args[0] : "d:\\MyProg\\Read";
        string srcPath = Path.Combine(baseDir, "assets", "app_icon_source.png");
        Directory.CreateDirectory(Path.GetDirectoryName(srcPath));

        using (var src = DrawIcon(1024))
        {
            src.Save(srcPath, ImageFormat.Png);
            Console.WriteLine("Source: " + srcPath);

            var targets = new[]
            {
                new { Folder = "mipmap-xxxhdpi", Size = 192 },
                new { Folder = "mipmap-xxhdpi", Size = 144 },
                new { Folder = "mipmap-xhdpi", Size = 96 },
                new { Folder = "mipmap-hdpi", Size = 72 },
                new { Folder = "mipmap-mdpi", Size = 48 },
            };
            foreach (var t in targets)
            {
                string outDir = Path.Combine(baseDir, "android", "app", "src", "main", "res", t.Folder);
                Directory.CreateDirectory(outDir);
                string outPath = Path.Combine(outDir, "ic_launcher.png");
                using (var dst = ScaleImage(src, t.Size, t.Size))
                {
                    dst.Save(outPath, ImageFormat.Png);
                }
                Console.WriteLine("  [" + t.Folder + "] " + outPath);
            }
        }
        Console.WriteLine("Done!");
    }

    static Bitmap DrawIcon(int size)
    {
        var bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.CompositingQuality = CompositingQuality.HighQuality;
            g.Clear(Color.Transparent);

            // 绘制坐标全部在 0..1000 的归一化空间
            float s = 1000.0f;
            Color color = Color.FromArgb(74, 144, 226);

            // ===== 1. 主茎 (略呈 S 形, 从底部偏左向上弯曲) =====
            // 起点: (300, 880), 终点: (490, 80) 顶部叶基
            using (var pen = MakePen(color, 36.0f))
            {
                var path = new GraphicsPath();
                path.AddBezier(
                    new PointF(s * 0.30f, s * 0.88f),  // 起点
                    new PointF(s * 0.45f, s * 0.55f),  // 控制1
                    new PointF(s * 0.50f, s * 0.30f),  // 控制2
                    new PointF(s * 0.50f, s * 0.10f)); // 终点(顶叶基部)
                g.DrawPath(pen, path);
            }

            // ===== 2. 顶部叶 (单叶, 向上) =====
            DrawSingleLeaf(g, color,
                baseX: 0.50f, baseY: 0.10f,
                tipX: 0.50f, tipY: 0.02f,
                side: +1,  // 只有右小叶
                sideTipX: 0.55f, sideTipY: 0.06f);

            // ===== 3. 右侧大叶 (主叶, 从主茎中上部向右上方展开) =====
            // 主叶茎: 从主茎 (0.48, 0.32) 向右上方 (0.85, 0.18)
            // 侧叶 2-3 对
            DrawPinnateLeaf(g, color,
                baseX: 0.48f, baseY: 0.32f,       // 主茎连接点
                tipX: 0.85f, tipY: 0.18f,         // 主叶尖
                leafSide: +1,                      // 侧叶在外侧(右上)
                numPairs: 3,
                spreadAngle: 30,                   // 侧叶与主茎的张开角度
                leafScale: 0.32f);                 // 侧叶长度比例

            // ===== 4. 左侧大叶 (中下, 向左) =====
            DrawPinnateLeaf(g, color,
                baseX: 0.42f, baseY: 0.55f,       // 主茎连接点
                tipX: 0.13f, tipY: 0.42f,         // 主叶尖
                leafSide: -1,                      // 侧叶在外侧(左下)
                numPairs: 3,
                spreadAngle: 30,
                leafScale: 0.30f);

            // ===== 5. 底部右侧小叶 =====
            DrawSingleLeaf(g, color,
                baseX: 0.36f, baseY: 0.72f,
                tipX: 0.55f, tipY: 0.78f,
                side: -1,
                sideTipX: 0.42f, sideTipY: 0.82f);
        }
        return bmp;
    }

    // 绘制一片完整的羽状复叶（主茎 + 多对侧叶）
    static void DrawPinnateLeaf(Graphics g, Color color,
        float baseX, float baseY, float tipX, float tipY,
        int leafSide, int numPairs, float spreadAngle, float leafScale)
    {
        float s = 1000.0f;
        // 主茎
        using (var mainPen = MakePen(color, 30.0f))
        {
            var path = new GraphicsPath();
            // 沿主茎方向: 让主茎从基部向叶尖平缓延伸(允许小曲率)
            float dx = tipX - baseX;
            float dy = tipY - baseY;
            // 控制点: 偏向中点, 微微弯曲
            float c1x = baseX + dx * 0.33f + leafSide * Math.Abs(dy) * 0.05f;
            float c1y = baseY + dy * 0.33f - leafSide * Math.Abs(dx) * 0.05f;
            float c2x = baseX + dx * 0.66f + leafSide * Math.Abs(dy) * 0.10f;
            float c2y = baseY + dy * 0.66f - leafSide * Math.Abs(dx) * 0.10f;
            path.AddBezier(
                new PointF(s * baseX, s * baseY),
                new PointF(s * c1x, s * c1y),
                new PointF(s * c2x, s * c2y),
                new PointF(s * tipX, s * tipY));
            g.DrawPath(mainPen, path);
        }

        // 侧叶对
        using (var pen = MakePen(color, 26.0f))
        {
            float dx = tipX - baseX;
            float dy = tipY - baseY;
            float stemLen = (float)Math.Sqrt(dx * dx + dy * dy);
            float stemAngle = (float)Math.Atan2(dy, dx);

            // 沿主茎生成 numPairs 对侧叶 (从基部 0.18 到 0.85)
            for (int i = 1; i <= numPairs; i++)
            {
                float t = 0.18f + 0.67f * i / (numPairs + 0.3f);
                float px = baseX + dx * t;
                float py = baseY + dy * t;

                // 侧叶长度: 中部最大, 末端稍小
                float lenScale = (float)Math.Sin(Math.PI * t) * 0.6f + 0.4f;
                float leafLen = stemLen * leafScale * lenScale;

                // 上侧叶 (在主茎上侧, 即 leafSide 方向)
                float angUpper = stemAngle + leafSide * spreadAngle * (float)(Math.PI / 180.0);
                float ux = px + (float)Math.Cos(angUpper) * leafLen;
                float uy = py + (float)Math.Sin(angUpper) * leafLen;
                g.DrawLine(pen, s * px, s * py, s * ux, s * uy);

                // 下侧叶 (在主茎下侧, 即 -leafSide 方向), 比上侧叶短一些
                float angLower = stemAngle - leafSide * spreadAngle * 0.8f * (float)(Math.PI / 180.0);
                float leafLenLower = leafLen * 0.7f;
                float lx2 = px + (float)Math.Cos(angLower) * leafLenLower;
                float ly2 = py + (float)Math.Sin(angLower) * leafLenLower;
                g.DrawLine(pen, s * px, s * py, s * lx2, s * ly2);
            }
        }
    }

    // 绘制单叶 (主茎 + 一片侧叶)
    static void DrawSingleLeaf(Graphics g, Color color,
        float baseX, float baseY, float tipX, float tipY,
        int side, float sideTipX, float sideTipY)
    {
        float s = 1000.0f;
        using (var pen = MakePen(color, 28.0f))
        {
            g.DrawLine(pen, s * baseX, s * baseY, s * tipX, s * tipY);
            g.DrawLine(pen, s * baseX, s * baseY, s * sideTipX, s * sideTipY);
        }
    }

    static Pen MakePen(Color c, float w)
    {
        var pen = new Pen(c, w);
        pen.StartCap = LineCap.Round;
        pen.EndCap = LineCap.Round;
        pen.LineJoin = LineJoin.Round;
        return pen;
    }

    static Bitmap ScaleImage(Bitmap src, int w, int h)
    {
        var dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(dst))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.CompositingQuality = CompositingQuality.HighQuality;
            g.Clear(Color.Transparent);
            g.DrawImage(src, 0, 0, w, h);
        }
        return dst;
    }
}
