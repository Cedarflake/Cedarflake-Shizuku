#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  FlMethodChannel* activation;
  FlValue* pending;
  gboolean ready;
  gboolean closing;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void activation_call(FlMethodChannel*, FlMethodCall* call, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  const gchar* method = fl_method_call_get_name(call);
  if (g_str_equal(method, "ready") || g_str_equal(method, "takePending")) {
    self->ready = TRUE;
    g_autoptr(FlValue) batch = self->pending;
    self->pending = fl_value_new_list();
    fl_method_call_respond_success(call, batch, nullptr);
  } else if (g_str_equal(method, "closing")) {
    self->closing = TRUE;
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  if (self->activation != nullptr) {
    GtkWindow* window = gtk_application_get_active_window(GTK_APPLICATION(self));
    if (window && !self->closing) gtk_window_present(window);
    return;
  }
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);

  gtk_window_set_title(window, "Shizuku");
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  if (executable != nullptr) {
    g_autofree gchar* root = g_path_get_dirname(executable);
    g_autofree gchar* icon = g_build_filename(
        root, "data", "flutter_assets", "assets", "branding", "shizuku.png", nullptr);
    gtk_window_set_icon_from_file(window, icon, nullptr);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();

  FlView* view = fl_view_new(project);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->activation = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "cedarflake.shizuku/activation", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->activation, activation_call,
                                            self, nullptr);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// GApplication forwards subsequent launches (including their working directory)
// to the catalog owner through the user's session bus.
static gint command_line(GApplication* app, GApplicationCommandLine* line) {
  MyApplication* self = MY_APPLICATION(app);
  if (self->closing) return 1;
  gint argc = 0;
  g_auto(GStrv) argv = g_application_command_line_get_arguments(line, &argc);
  const gchar* cwd = g_application_command_line_get_cwd(line);
  if (argc > 65 || !cwd || !g_utf8_validate(cwd, -1, nullptr) ||
      fl_value_get_length(self->pending) >= 32) return 1;
  g_autoptr(FlValue) arguments = fl_value_new_list();
  for (int i = 1; i < argc; ++i) {
    if (!g_utf8_validate(argv[i], -1, nullptr)) return 1;
    fl_value_append_take(arguments, fl_value_new_string(argv[i]));
  }
  FlValue* request = fl_value_new_map();
  fl_value_set_string_take(request, "arguments", fl_value_ref(arguments));
  fl_value_set_string_take(request, "workingDirectory", fl_value_new_string(cwd));
  fl_value_append_take(self->pending, request);
  g_application_activate(app);
  if (self->ready) {
    fl_method_channel_invoke_method(self->activation, "pending", nullptr,
                                    nullptr, nullptr, nullptr);
  }
  return 0;
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_object(&self->activation);
  g_clear_pointer(&self->pending, fl_value_unref);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->command_line = command_line;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->pending = fl_value_new_list();
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_HANDLES_COMMAND_LINE, nullptr));
}
