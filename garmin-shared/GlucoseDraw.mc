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
            var endY = y + direction * size;
            dc.drawLine(x, y - direction * size, x, endY);
            dc.drawLine(x, endY, x - head, endY - direction * head);
            dc.drawLine(x, endY, x + head, endY - direction * head);
            if (doubleArrow) {
                var secondY = endY - direction * size * 0.5;
                dc.drawLine(x, secondY, x - head, secondY - direction * head);
                dc.drawLine(x, secondY, x + head, secondY - direction * head);
            }
        }
        dc.setPenWidth(1);
    }
}
