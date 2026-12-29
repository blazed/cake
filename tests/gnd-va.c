/* Hardware smoke test: compile in the patched GND build with src/wfd/wfd-
 * {media-factory,media,video-codec,resolution}.c and gstreamer-rtsp-server-1.0.
 * Run with GND's plugins on a VA H.264 machine, then again with --fallback. */
#include <gst/video/video.h>
#include "wfd-media-factory.h"

static GstElement *source (WfdMediaFactory *factory, gpointer data)
{
  return gst_object_ref_sink (gst_parse_bin_from_description (
    "videotestsrc pattern=white num-buffers=1 ! video/x-raw,format=BGRx,"
    "width=2880,height=1920,pixel-aspect-ratio=1/1 ! imagefreeze num-buffers=4",
    TRUE, NULL));
}

int main (int argc, char **argv)
{
  gst_init (&argc, &argv);
  gboolean fallback = argc == 2 && g_str_equal (argv[1], "--fallback");
  if (fallback)
    {
      g_autoptr(GstPluginFeature) va = gst_registry_lookup_feature (gst_registry_get (), "vapostproc");
      g_assert_nonnull (va);
      gst_registry_remove_feature (gst_registry_get (), va);
    }

  g_autoptr(WfdMediaFactory) factory = wfd_media_factory_new ();
  g_auto(GStrv) video = NULL, audio = NULL;
  g_assert_true (wfd_media_factory_lookup_encoders (factory, PROFILE_LAST, &video, &audio));
  g_signal_connect (factory, "create-source", G_CALLBACK (source), NULL);
  g_autoptr(GstElement) pipeline = gst_pipeline_new (NULL);
  GstBin *bin = GST_BIN (pipeline);
  GstElement *queue = wfd_media_factory_create_video_element (factory, bin);
  GstElement *sink = gst_parse_bin_from_description (
    "vah264dec ! video/x-raw,format=NV12 ! appsink name=frames sync=false", TRUE, NULL);
  gst_bin_add (bin, sink);
  g_assert_true (gst_element_link (queue, sink));
  WfdVideoCodec codec = { .profile = WFD_H264_PROFILE_BASE, .level = 16, .cea_sup = 0x194ff };
  g_autoptr(WfdResolution) mode = wfd_select_mode (codec.cea_sup, "force-60");
  WfdParams params = { .selected_codec = &codec, .selected_resolution = mode };
  wfd_configure_media_element (bin, &params);
  g_autoptr(GstElement) scale = gst_bin_get_by_name (bin, "wfd-scale");
  g_assert_cmpstr (GST_OBJECT_NAME (gst_element_get_factory (scale)), ==,
                   fallback ? "videoscale" : "vapostproc");

  g_autoptr(GstElement) frames = gst_bin_get_by_name (bin, "frames");
  gst_element_set_state (pipeline, GST_STATE_PLAYING);
  g_autoptr(GstSample) sample = NULL;
  g_signal_emit_by_name (frames, "try-pull-sample", 5 * GST_SECOND, &sample);
  g_assert_nonnull (sample);
  GstVideoInfo info;
  g_assert_true (gst_video_info_from_caps (&info, gst_sample_get_caps (sample)));
  g_assert_cmpint (info.width, ==, 1920);
  g_assert_cmpint (info.height, ==, 1080);
  g_assert_cmpint (info.fps_n, ==, 60 * info.fps_d);
  GstVideoFrame frame;
  g_assert_true (gst_video_frame_map (&frame, &info, gst_sample_get_buffer (sample), GST_MAP_READ));
  /* Padding used to turn both edges green (zero Y, U and V). */
  guint8 *row = GST_VIDEO_FRAME_COMP_DATA (&frame, 0) + 540 * GST_VIDEO_FRAME_COMP_STRIDE (&frame, 0);
  g_assert_cmpint (row[0], >, 225);
  g_assert_cmpint (row[1919], >, 225);
  gst_video_frame_unmap (&frame);
  gst_element_set_state (pipeline, GST_STATE_NULL);
  return 0;
}
