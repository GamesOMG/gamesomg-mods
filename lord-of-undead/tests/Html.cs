// Html: the fakes' drawings as a web page, so the box can be looked at without the game: the same rectangles, sizes and
// colours, Arial standing in for the game's own font (the same widths). It is a drawing, not a screenshot.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using UnityEngine;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal static class Html
    {
        static string C(Color c) => "rgba(" + (int)(c.r * 255) + "," + (int)(c.g * 255) + "," + (int)(c.b * 255) + "," + c.a.ToString(CultureInfo.InvariantCulture) + ")";
        // text as the game shows it: its colour is taken for a linear value (Panel.Ask)
        internal static Color Seen(Color c) => new Color(Lin(c.r), Lin(c.g), Lin(c.b), c.a);
        internal static float Lin(float v) => v <= 0.04045f ? v / 12.92f : (float)Math.Pow((v + 0.055) / 1.055, 2.4);
        static string N(float v) => v.ToString("0.#", CultureInfo.InvariantCulture);

        public static string Page(List<(string, List<Drawn>)> shots, int w, int h)
        {
            var sb = new StringBuilder("<!doctype html><meta charset=utf-8><style>body{margin:0;background:#3c4a3a;display:flex;gap:16px}" +
                ".p{position:relative;width:490px;height:" + h + "px;overflow:hidden;flex:none}" +
                ".p>*{position:absolute;box-sizing:border-box;font-family:Arial;line-height:1.15;overflow:hidden}</style>");
            float left = w - 490;
            foreach (var (name, log) in shots)
            {
                sb.Append("<div class=p title=\"" + name + "\">");
                foreach (var d in log)
                {
                    string at = "left:" + N(d.R.x - left) + "px;top:" + N(d.R.y) + "px;width:" + N(d.R.width) + "px;height:" + N(d.R.height) + "px;";
                    if (d.Kind == "tex")
                    {
                        if (d.Tex.W == 1) sb.Append("<div style=\"" + at + "background:" + C(d.Tex.Px[0]) + "\"></div>");
                        else sb.Append("<img style=\"" + at + "\" src=\"data:image/png;base64," + Convert.ToBase64String(Png(d.Tex)) + "\">");
                        continue;
                    }
                    var s = d.Style; var a = s.alignment;
                    sb.Append("<div style=\"" + at + "display:flex;color:" + C(Seen(s.normal.textColor)) + ";font-size:" + s.fontSize + "px;");
                    if (s.fontStyle == FontStyle.Bold) sb.Append("font-weight:bold;");
                    if (!s.wordWrap) sb.Append("white-space:pre;");
                    if (a == TextAnchor.MiddleLeft || a == TextAnchor.MiddleRight) sb.Append("align-items:center;");
                    if (a == TextAnchor.LowerLeft) sb.Append("align-items:flex-end;");
                    if (a == TextAnchor.MiddleRight) sb.Append("justify-content:flex-end;");
                    if (d.Kind == "box") sb.Append("border:1px solid #555;background:rgba(0,0,0,.35);padding-left:" + s.padding.left + "px;");
                    sb.Append("\">" + System.Net.WebUtility.HtmlEncode(d.Text) + "</div>");
                }
                sb.Append("</div>");
            }
            return sb.ToString();
        }

        static byte[] Png(Texture2D t)
        {
            var raw = new MemoryStream();
            for (int y = 0; y < t.H; y++)
            {
                raw.WriteByte(0);
                for (int x = 0; x < t.W; x++)
                {
                    var c = t.Px[y * t.W + x];
                    foreach (var v in new[] { c.r, c.g, c.b, c.a }) raw.WriteByte((byte)(Math.Max(0, Math.Min(1, v)) * 255));
                }
            }
            var z = new MemoryStream();
            using (var s = new ZLibStream(z, CompressionLevel.Optimal, true)) s.Write(raw.ToArray());
            var o = new MemoryStream();
            o.Write(new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 });
            byte[] I(int v) => new[] { (byte)(v >> 24), (byte)(v >> 16), (byte)(v >> 8), (byte)v };
            void Chunk(string n, byte[] b)
            {
                var x = Encoding.ASCII.GetBytes(n).Concat(b).ToArray();
                uint c = 0xffffffff;
                foreach (var q in x) { c ^= q; for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? (c >> 1) ^ 0xEDB88320 : c >> 1; }
                o.Write(I(b.Length)); o.Write(x); o.Write(I((int)(c ^ 0xffffffff)));
            }
            Chunk("IHDR", I(t.W).Concat(I(t.H)).Concat(new byte[] { 8, 6, 0, 0, 0 }).ToArray());
            Chunk("IDAT", z.ToArray());
            Chunk("IEND", new byte[0]);
            return o.ToArray();
        }
    }
}
