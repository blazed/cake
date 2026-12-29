#include "wfd-video-codec.h"

static void check (guint32 cea, const char *mode, int height, int fps)
{
  g_autoptr(WfdResolution) res = wfd_select_mode (cea, mode);
  g_assert_cmpint (res->height, ==, height);
  g_assert_cmpint (res->refresh_rate, ==, fps);
  g_assert_false (res->interlaced);
}

int main (void)
{
  const guint32 lg = 0x194ff; /* LG UQ70003LB omits CEA 1080p60. */
  check (lg, "auto", 1080, 30);
  check (lg, "smooth", 720, 60);
  check (lg, "force-60", 1080, 60);
  check (lg | (1u << 8), "auto", 1080, 60);
  check (lg | (1u << 8), "quality", 1080, 30);
  check (1u << 6, "quality", 720, 60);
  check (1u << 7, "smooth", 1080, 30);
  return 0;
}
