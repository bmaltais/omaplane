// Throwaway: one Qt window that is a Wayland compositor for the apps given on the command line.
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QOpenGLContext>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSocketNotifier>
#include <QSurfaceFormat>
#include <QTimer>
#include <QWaylandBufferRef>
#include <QWaylandQuickItem>
#include <QWaylandSurface>
#include <csignal>
#include <cstdio>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <unistd.h>

static int sigFd[2];

// What the compositor is really drawing from, per surface: a GPU buffer or shared memory (a CPU copy).
static void reportBuffers(QQuickItem *item)
{
    if (auto *w = qobject_cast<QWaylandQuickItem *>(item); w && w->surface()) {
        const QWaylandBufferRef b = w->view()->currentBuffer();
        if (b.hasBuffer())
            std::fprintf(stderr, "buffer %s %dx%d\n", b.isSharedMemory() ? "shm(cpu)" : "gpu", b.size().width(),
                         b.size().height());
    }
    for (QQuickItem *c : item->childItems()) reportBuffers(c);
}

// Qt gives a clicked popup the keyboard (ShellSurfaceItem's popup items take focus on click), and chromium
// then closes the menu before the click lands. Turn that off on any hosted item that sits inside another one.
class PopupFocus : public QObject {
    bool eventFilter(QObject *o, QEvent *e) override {
        if (e->type() != QEvent::MouseButtonPress) return false;
        if (auto *item = qobject_cast<QWaylandQuickItem *>(o))
            for (QQuickItem *p = item->parentItem(); p; p = p->parentItem())
                if (qobject_cast<QWaylandQuickItem *>(p)) item->setFocusOnClick(false);
        return false;
    }
};

// F-keys belong to the host; everything else goes to the focused app.
class Keys : public QObject {
    QObject *root;
public:
    explicit Keys(QObject *r) : root(r) {}
    bool eventFilter(QObject *o, QEvent *e) override {
        if (e->type() != QEvent::KeyPress && e->type() != QEvent::KeyRelease) return false;
        const int k = static_cast<QKeyEvent *>(e)->key();
        if (k < Qt::Key_F1 || k > Qt::Key_F10 || k == Qt::Key_F5) return false;
        if (e->type() == QEvent::KeyPress)
            QMetaObject::invokeMethod(root, "hostKey", Q_ARG(QVariant, k - Qt::Key_F1 + 1));
        return true;
    }
};

int main(int argc, char **argv)
{
    QCoreApplication::setAttribute(Qt::AA_ShareOpenGLContexts);
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL); // dmabuf import is GL only
    QSurfaceFormat format = QSurfaceFormat::defaultFormat();
    format.setSamples(4);
    QSurfaceFormat::setDefaultFormat(format);
    QGuiApplication app(argc, argv);

    // Qt's own window and our compositor read the same variable for different lists. Let the window
    // pick its integration first, then ask the compositor for linux-dmabuf as well (not on by default).
    { QOpenGLContext probe; probe.create(); }
    const QByteArray before = qgetenv("QT_WAYLAND_CLIENT_BUFFER_INTEGRATION");
    qputenv("QT_WAYLAND_CLIENT_BUFFER_INTEGRATION",
            qEnvironmentVariable("HOST_BUFFERS", "wayland-egl;linux-dmabuf-v1").toUtf8());

    const QString socket = QStringLiteral("omaplane-qt-proto-%1").arg(getpid());
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("hostSocket", socket);
    engine.rootContext()->setContextProperty("hostRender", qEnvironmentVariable("HOST_RENDER"));
    engine.rootContext()->setContextProperty("hostFlat", qEnvironmentVariableIsSet("HOST_FLAT"));
    engine.loadFromModule("Proto", "Main");
    if (engine.rootObjects().isEmpty()) return 1;
    QObject *root = engine.rootObjects().constFirst();
    auto *window = root->property("win").value<QQuickWindow *>();
    if (!window) { std::fprintf(stderr, "no window\n"); return 1; }
    Keys keys(root);
    window->installEventFilter(&keys);
    PopupFocus popupFocus;
    if (!qEnvironmentVariableIsSet("HOST_QT_POPUP_FOCUS")) app.installEventFilter(&popupFocus);

    // HOST_STATS=1: frames Qt actually swapped, once a second.
    int frames = 0;
    QTimer stats;
    if (qEnvironmentVariableIsSet("HOST_STATS")) {
        QObject::connect(window, &QQuickWindow::frameSwapped, &app, [&] { ++frames; }, Qt::QueuedConnection);
        QObject::connect(&stats, &QTimer::timeout, &app, [&] {
            std::fprintf(stderr, "stats fps=%d\n", frames);
            frames = 0;
            for (const QVariant &slab : root->property("slabs").toList())
                if (auto *item = slab.value<QObject *>()->property("item").value<QQuickItem *>()) reportBuffers(item);
        });
        stats.start(1000);
    }

    // SIGTERM/SIGINT leave through the event loop, so that the children are stopped.
    socketpair(AF_UNIX, SOCK_STREAM, 0, sigFd);
    QSocketNotifier notifier(sigFd[1], QSocketNotifier::Read);
    QObject::connect(&notifier, &QSocketNotifier::activated, &app, &QCoreApplication::quit);
    auto onSignal = [](int) { char c = 1; (void)!write(sigFd[0], &c, 1); };
    std::signal(SIGTERM, onSignal);
    std::signal(SIGINT, onSignal);

    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert("WAYLAND_DISPLAY", socket);
    env.remove("DISPLAY");
    env.remove("XAUTHORITY");
    env.remove("WAYLAND_DEBUG");
    env.remove("QT_WAYLAND_CLIENT_BUFFER_INTEGRATION");
    if (!before.isEmpty()) env.insert("QT_WAYLAND_CLIENT_BUFFER_INTEGRATION", QString::fromUtf8(before));
    if (env.contains("APP_WAYLAND_DEBUG")) env.insert("WAYLAND_DEBUG", "1");

    QList<QProcess *> children;
    for (const QString &cmd : app.arguments().mid(1)) {
        auto *p = new QProcess(&app);
        p->setProcessEnvironment(env);
        p->setProcessChannelMode(QProcess::ForwardedChannels);
        p->setChildProcessModifier([] { prctl(PR_SET_PDEATHSIG, SIGTERM); });
        p->start("/bin/sh", {"-c", "exec " + cmd});
        p->waitForStarted();
        std::fprintf(stderr, "started pid=%lld %s\n", p->processId(), qPrintable(cmd));
        children << p;
    }

    const int rc = app.exec();
    for (QProcess *p : children) p->terminate();
    for (QProcess *p : children)
        if (!p->waitForFinished(5000)) p->kill();
    return rc;
}
