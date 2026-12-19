#include "GStreamerRuntime.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLoggingCategory>

#include <gst/gst.h>

Q_LOGGING_CATEGORY(gstreamerRuntimeLog, "smstudio.media.gstreamer")

bool GStreamerRuntime::initialize(QString* errorMessage) {
    if (m_initialized) {
        return true;
    }

#ifdef Q_OS_WIN
    const QDir applicationDirectory(QCoreApplication::applicationDirPath());
    const QString pluginDirectory =
        applicationDirectory.filePath(QStringLiteral("lib/gstreamer-1.0"));
    const QString pluginScanner =
        applicationDirectory.filePath(QStringLiteral("gst-plugin-scanner.exe"));
    if (QFileInfo::exists(pluginDirectory) && QFileInfo::exists(pluginScanner)) {
        qputenv("GST_PLUGIN_PATH", QFile::encodeName(pluginDirectory));
        qputenv("GST_PLUGIN_SYSTEM_PATH", QFile::encodeName(pluginDirectory));
        qputenv("GST_PLUGIN_SCANNER", QFile::encodeName(pluginScanner));
    }
#endif

    GError* error = nullptr;
    int argc = 0;
    char** argv = nullptr;
    if (!gst_init_check(&argc, &argv, &error)) {
        if (errorMessage) {
            *errorMessage = error
                ? QString::fromUtf8(error->message)
                : QStringLiteral("GStreamer initialization failed.");
        }
        if (error) {
            g_error_free(error);
        }
        return false;
    }

    m_initialized = true;
    qCInfo(gstreamerRuntimeLog)
        << "GStreamer initialized; receiving pipelines are created on demand.";
    return true;
}

void GStreamerRuntime::shutdown() noexcept {
    if (!m_initialized) {
        return;
    }
    gst_deinit();
    m_initialized = false;
}

bool GStreamerRuntime::isInitialized() const {
    return m_initialized;
}
