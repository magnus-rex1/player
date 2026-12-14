module player;
import std::math;

fn float dist_to_arc(float px, float py, float cx, float cy, float r, float a_min, float a_max)
{
    float dx    = px - cx;
    float dy    = py - cy;
    float angle = math::atan2(dy, dx);
    if (angle >= a_min && angle <= a_max)
    {
        return math::abs(math::hypot(dx, dy) - r);
    }
    float p0x = cx + r * math::cos(a_min);
    float p0y = cy + r * math::sin(a_min);
    float p1x = cx + r * math::cos(a_max);
    float p1y = cy + r * math::sin(a_max);
    return math::min(math::hypot(px - p0x, py - p0y), math::hypot(px - p1x, py - p1y));
}
