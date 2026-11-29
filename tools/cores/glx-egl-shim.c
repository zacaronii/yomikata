/* GLX answers for a core built to find OpenGL through GLEW's GLX path, run under the harness's EGL context.
 *
 * The harness draws with Mesa through EGL on no display at all (EGL_PLATFORM=surfaceless): there is no X server
 * and so no GLX. A core whose GLEW was built for GLX (PPSSPP's libretro build is) asks GLX for the current
 * display when it starts drawing, gets none, and gives up ("Failed to initialize glew!"): the game runs, but
 * nothing is drawn. Loaded globally before such a core (libretro.Core does that for the cores in GLX_SHIM),
 * these few GLX functions answer in its place: a display that is never used, GLX 1.4, no GLX extensions; and every
 * function the core looks up by name is looked up through EGL instead, from the context the harness made current.
 * Nothing else of GLX is given, and no other core is touched.
 *
 * Built by tools/Dockerfile.harness into /opt/yomikata/lib/glx-egl-shim.so:
 *     cc -shared -fPIC -O2 -o glx-egl-shim.so glx-egl-shim.c -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <string.h>

typedef void (*proc)(void);
typedef proc (*egl_get_proc)(const char *);

static char display_stand_in;       /* what glXGetCurrentDisplay gives: never read, only compared with NULL */

void *glXGetCurrentDisplay(void) { return &display_stand_in; }
void *glXGetCurrentContext(void) { return &display_stand_in; }

int glXQueryVersion(void *display, int *major, int *minor)
{
    (void)display;
    if (major) *major = 1;
    if (minor) *minor = 4;
    return 1;
}

const char *glXGetClientString(void *display, int name) { (void)display; (void)name; return ""; }
const char *glXQueryExtensionsString(void *display, int screen) { (void)display; (void)screen; return ""; }
const char *glXQueryServerString(void *display, int screen, int name)
{
    (void)display; (void)screen; (void)name;
    return "";
}

proc glXGetProcAddressARB(const unsigned char *name)
{
    static egl_get_proc egl;
    if (!name)
        return 0;
    if (strncmp((const char *)name, "glX", 3) == 0)           /* this file's own, where it has them */
        return (proc)dlsym(RTLD_DEFAULT, (const char *)name);
    if (!egl) {
        void *lib = dlopen("libEGL.so.1", RTLD_NOW | RTLD_GLOBAL);
        egl = lib ? (egl_get_proc)dlsym(lib, "eglGetProcAddress") : 0;
    }
    return egl ? egl((const char *)name) : 0;
}

proc glXGetProcAddress(const unsigned char *name) { return glXGetProcAddressARB(name); }
