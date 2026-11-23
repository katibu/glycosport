using Toybox.Graphics;
using Toybox.Lang;

// Shared by the Data Field and the Glance.
(:glance)
module GlucoseDraw {
    // sg is always mg/dL; `unit` is only the display preference.
    function text(reading) as Lang.String {
        var unit = reading["unit"];
        if (unit != null && unit.equals("mmol") && reading["sg"] instanceof Lang.Number) {
            return (reading["sg"] / 18.016).format("%.1f");
        }
        return reading["sg"].toString();
    }

    // Flat, single, diagonal or double arrow centred on (x, y); `size` is half its length.
    function trendArrow(dc as Graphics.Dc, trend, x, y, size, pen, color) as Void {
        var direction = 0;
        var diagonal = false;
        var doubleArrow = false;
        if (trend != null) {
            if (trend.equals("up") || trend.equals("upRight") || trend.equals("doubleUp")) { direction = -1; }
            if (trend.equals("down") || trend.equals("downRight") || trend.equals("doubleDown")) { direction = 1; }
            diagonal = trend.equals("upRight") || trend.equals("downRight");
            doubleArrow = trend.equals("doubleUp") || trend.equals("doubleDown");
        }
        var head = size * 0.4;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen);
        if (direction == 0) {
            dc.drawLine(x - size, y, x + size, y);
            dc.drawLine(x + size, y, x + size - head, y - head);
            dc.drawLine(x + size, y, x + size - head, y + head);
        } else if (diagonal) {
            var endX = x + size;
            var endY = y + direction * size;
            dc.drawLine(x - size, y - direction * size, endX, endY);
            dc.drawLine(endX, endY, endX - head * 1.3, endY - direction * head * 0.3);
            dc.drawLine(endX, endY, endX - head * 0.3, endY - direction * head * 1.3);
        } else {
            // A fast change is two whole arrows side by side (↓↓), narrower than the diagonal arrow.
            var tip = doubleArrow ? head * 0.75 : head;
            var offset = doubleArrow ? tip + pen * 1.5 : 0;
            var endY = y + direction * size;
            // Centred on x, so the pair is no wider than the diagonal arrow (the glance has little room on its right).
            for (var i = doubleArrow ? -1 : 0; i <= (doubleArrow ? 1 : 0); i += 2) {
                var ax = x + i * offset;
                dc.drawLine(ax, y - direction * size, ax, endY);
                dc.drawLine(ax, endY, ax - tip, endY - direction * tip);
                dc.drawLine(ax, endY, ax + tip, endY - direction * tip);
            }
        }
        dc.setPenWidth(1);
    }
}
