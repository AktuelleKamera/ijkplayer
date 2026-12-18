/*
 * Copyright (c) 2016 Bilibili
 * copyright (c) 2016 Zhang Rui <bbcallen@gmail.com>
 *
 * This file is part of ijkPlayer.
 *
 * ijkPlayer is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 *
 * ijkPlayer is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with ijkPlayer; if not, write to the Free Software
 * Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA
 */

#ifndef __APPLE__

#include "ijksdl_egl.h"

#include <stdlib.h>
#include <stdbool.h>
#include <unistd.h>
#include "ijksdl/ijksdl_gles2.h"
#include "ijksdl/ijksdl_log.h"
#include "ijksdl/ijksdl_vout.h"
#include "ijksdl/ijksdl_timer.h"
#include "ijksdl/ijksdl_fourcc.h"
#include "ijksdl/gles2/internal.h"
#ifdef __ANDROID__
#include "android/ijksdl_android_jni.h"
#if !defined(IJK_ANDROID_LEGACY_SURFACE)
#include <android/native_window.h>
#endif
#endif
#if defined(IJK_ANDROID_LEGACY_SURFACE)
#include <dlfcn.h>
#include <sys/system_properties.h>
#endif

#define IJK_EGL_RENDER_BUFFER 0

typedef struct IJK_EGL_Opaque {
    IJK_GLES2_Renderer *renderer;
    Uint64 bind_ms, render_ms, swap_ms, unbind_ms;
    unsigned frame_count;
    unsigned surface_size_frames;
    int fixed_size;
    int retain_context;
    int render_tid;
    unsigned int output_format;
    int shared_surface;
    unsigned context_generation;
    int shared_rect_logged;
} IJK_EGL_Opaque;

static EGLBoolean IJK_EGL_isValid(IJK_EGL* egl)
{
    if (egl &&
        egl->window &&
        egl->display &&
        egl->surface &&
        egl->context) {
        return EGL_TRUE;
    }

    return EGL_FALSE;
}

void IJK_EGL_terminate(IJK_EGL* egl)
{
    if (!IJK_EGL_isValid(egl))
        return;

    if (egl->opaque)
        IJK_GLES2_Renderer_freeP(&egl->opaque->renderer);

    if (egl->display) {
        eglMakeCurrent(egl->display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        if (egl->context)
            eglDestroyContext(egl->display, egl->context);
        if (egl->surface)
            eglDestroySurface(egl->display, egl->surface);
        eglTerminate(egl->display);
        eglReleaseThread(); // FIXME: call at thread exit
    }

    egl->context = EGL_NO_CONTEXT;
    egl->surface = EGL_NO_SURFACE;
    egl->display = EGL_NO_DISPLAY;
    egl->opaque->fixed_size = 0;
    egl->opaque->surface_size_frames = 0;
    egl->opaque->retain_context = 0;
    egl->opaque->render_tid = 0;
}

static int IJK_EGL_getSurfaceWidth(IJK_EGL* egl)
{
    EGLint width = 0;
    if (!eglQuerySurface(egl->display, egl->surface, EGL_WIDTH, &width)) {
        ALOGE("[EGL] eglQuerySurface(EGL_WIDTH) returned error %d", eglGetError());
        return 0;
    }

    return width;
}

static int IJK_EGL_getSurfaceHeight(IJK_EGL* egl)
{
    EGLint height = 0;
    if (!eglQuerySurface(egl->display, egl->surface, EGL_HEIGHT, &height)) {
        ALOGE("[EGL] eglQuerySurface(EGL_HEIGHT) returned error %d", eglGetError());
        return 0;
    }

    return height;
}

static EGLBoolean IJK_EGL_updateSurfaceSize(IJK_EGL* egl)
{
    if (!IJK_EGL_isValid(egl))
        return EGL_FALSE;

#ifdef __ANDROID__
    egl->width  = IJK_EGL_getSurfaceWidth(egl);
    egl->height = IJK_EGL_getSurfaceHeight(egl);

    return (egl->width > 0 && egl->height > 0) ? EGL_TRUE : EGL_FALSE;
#else
    // FIXME: other platform?
#endif
    return EGL_FALSE;
}

static EGLBoolean IJK_EGL_makeCurrent(IJK_EGL* egl, EGLNativeWindowType window,
                                     const SDL_VoutOverlay *overlay, unsigned int output_format,
                                     int shared_surface)
{
    if (window && window == egl->window &&
        egl->display &&
        egl->surface &&
        egl->context && egl->opaque->output_format == output_format &&
        egl->opaque->shared_surface == shared_surface) {

        if (egl->opaque->retain_context && egl->opaque->render_tid == gettid())
            return EGL_TRUE;
        if (!eglMakeCurrent(egl->display, egl->surface, egl->surface, egl->context)) {
            EGLint error = eglGetError();
            ALOGE("[EGL] eglMakeCurrent() failed (cached), error=0x%x; rebuilding context\n",
                  (unsigned)error);
            /* A driver or surface lifecycle event can invalidate the context
             * while these cached handles remain non-null. Returning here makes
             * every subsequent frame fail against the same stale context.
             * Drop its GL resources and rebuild the EGL objects below. */
            IJK_EGL_terminate(egl);
        } else {
            return EGL_TRUE;
        }
    }

    IJK_EGL_terminate(egl);
    egl->window = window;

    if (!window)
        return EGL_FALSE;

    EGLDisplay display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    if (display == EGL_NO_DISPLAY) {
        ALOGE("[EGL] eglGetDisplay failed\n");
        return EGL_FALSE;
    }


    EGLint major, minor;
    if (!eglInitialize(display, &major, &minor)) {
        ALOGE("[EGL] eglInitialize failed\n");
        return EGL_FALSE;   
    }
    ALOGI("[EGL] eglInitialize %d.%d\n", (int)major, (int)minor);


    static const EGLint configAttribs[] = {
        EGL_RENDERABLE_TYPE,    EGL_OPENGL_ES2_BIT,
        EGL_SURFACE_TYPE,       EGL_WINDOW_BIT,
        EGL_BLUE_SIZE,          8,
        EGL_GREEN_SIZE,         8,
        EGL_RED_SIZE,           8,
        EGL_NONE
    };

    static const EGLint contextAttribs[] = {
        EGL_CONTEXT_CLIENT_VERSION, 2,
        EGL_NONE
    };

    int prefer_rgb565 = output_format == SDL_FCC__GLES2_RGB565;
#if defined(IJK_ANDROID_LEGACY_SURFACE)
    char platform[PROP_VALUE_MAX] = {0};
    void *libc = dlopen("libc.so", RTLD_NOW);
    int (*property_get)(const char *, char *) = libc ? dlsym(libc, "__system_property_get") : NULL;
    /* Tall output uses the layout-sized surface. The fixed-size RGB565
     * path on Gingerbread can corrupt portrait buffers. */
    if (output_format == SDL_FCC__GLES2)
        prefer_rgb565 = property_get && property_get("ro.board.platform", platform) > 0 &&
                        !strcmp(platform, "msm7k");
    if (libc)
        dlclose(libc);
#endif
    EGLConfig config;
    EGLint numConfig = 0;
    if (prefer_rgb565 || output_format == SDL_FCC__GLES2_RGBA8888) {
        const EGLint color_attribs[] = {
            EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT,
            EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
            EGL_RED_SIZE, prefer_rgb565 ? 5 : 8,
            EGL_GREEN_SIZE, prefer_rgb565 ? 6 : 8,
            EGL_BLUE_SIZE, prefer_rgb565 ? 5 : 8,
            EGL_ALPHA_SIZE, prefer_rgb565 ? 0 : 8,
            EGL_BUFFER_SIZE, prefer_rgb565 ? 16 : 32,
            EGL_NONE
        };
        EGLConfig candidates[32];
        EGLint count = 0;
        if (eglChooseConfig(display, color_attribs, candidates, 32, &count)) {
            for (int i = 0; i < count && i < 32; ++i) {
                EGLint visual = 0;
                if (eglGetConfigAttrib(display, candidates[i], EGL_NATIVE_VISUAL_ID, &visual) &&
                    visual == (prefer_rgb565 ? 4 : 1)) {
                    config = candidates[i];
                    numConfig = 1;
                    break;
                }
            }
        }
        if (!numConfig && output_format != SDL_FCC__GLES2)
            ALOGW("[EGL] %s unavailable, using the default color config", prefer_rgb565 ? "RGB565" : "RGBA8888");
    }
    if (!numConfig && (!eglChooseConfig(display, configAttribs, &config, 1, &numConfig) || !numConfig)) {
        ALOGE("[EGL] eglChooseConfig failed\n");
        eglTerminate(display);
        return EGL_FALSE;
    }

#ifdef __ANDROID__
    {
        EGLint native_visual_id = 0;
        if (!eglGetConfigAttrib(display, config, EGL_NATIVE_VISUAL_ID, &native_visual_id)) {
            ALOGE("[EGL] eglGetConfigAttrib() returned error %d", eglGetError());
            eglTerminate(display);
            return EGL_FALSE;
        }

        int width = 0;
        int height = 0;
#if defined(IJK_ANDROID_LEGACY_SURFACE)
        if (!shared_surface && native_visual_id == 4 && overlay && overlay->w >= overlay->h && overlay->w > 0 && overlay->w <= 640 &&
            overlay->h > 0 && overlay->h <= 640) {
            width = overlay->w;
            height = overlay->h;
            int window_width = ANativeWindow_getWidth(window);
            int window_height = ANativeWindow_getHeight ? ANativeWindow_getHeight(window) : 0;
            if (window_width > 0 && window_height > 0) {
                if (width > window_width) {
                    height = (height * window_width + width / 2) / width;
                    width = window_width;
                }
                if (height > window_height) {
                    width = (width * window_height + height / 2) / height;
                    height = window_height;
                }
                if (width < 1 || height < 1)
                    width = height = 0;
            }
        }
#endif
        int ret = ANativeWindow_setBuffersGeometry(window, width, height, native_visual_id);
        if (ret && width) {
            width = height = 0;
            ret = ANativeWindow_setBuffersGeometry(window, width, height, native_visual_id);
        }
        ALOGI("[EGL] ANativeWindow_setBuffersGeometry(%d x %d, f=%d)", width, height, native_visual_id);
        if (ret) {
            ALOGE("[EGL] ANativeWindow_setBuffersGeometry(format) returned error %d", ret);
            eglTerminate(display);
            return EGL_FALSE;
        }
        egl->opaque->fixed_size = width != 0;
#if defined(IJK_ANDROID_LEGACY_SURFACE)
        /* The legacy vout applies surface changes on the render thread.
         * Keep the context current even with a layout-sized portrait surface. */
        egl->opaque->retain_context = shared_surface || egl->opaque->fixed_size ||
                                      (overlay && overlay->h > overlay->w);
#endif
        egl->width = egl->height = 0;
    }
#endif

    EGLSurface surface = eglCreateWindowSurface(display, config, window, NULL);
    if (surface == EGL_NO_SURFACE) {
        ALOGE("[EGL] eglCreateWindowSurface failed\n");
        eglTerminate(display);
        return EGL_FALSE;
    }

    EGLContext context = EGL_NO_CONTEXT;
#if defined(__ANDROID__) && defined(REBILI_ES3)
    EGLint renderable = 0;
    if (eglGetConfigAttrib(display, config, EGL_RENDERABLE_TYPE, &renderable) &&
        (renderable & 0x0040)) { /* EGL_OPENGL_ES3_BIT_KHR */
        const EGLint es3[] = { EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE };
        context = eglCreateContext(display, config, EGL_NO_CONTEXT, es3);
        if (context != EGL_NO_CONTEXT && !eglMakeCurrent(display, surface, surface, context)) {
            eglDestroyContext(display, context);
            context = EGL_NO_CONTEXT;
        }
        if (context == EGL_NO_CONTEXT) eglGetError();
    }
#endif
    if (context == EGL_NO_CONTEXT)
        context = eglCreateContext(display, config, EGL_NO_CONTEXT, contextAttribs);
    if (context == EGL_NO_CONTEXT) {
        ALOGE("[EGL] eglCreateContext failed\n");
        eglDestroySurface(display, surface);
        eglTerminate(display);
        return EGL_FALSE;
    }

    if (eglGetCurrentContext() != context && !eglMakeCurrent(display, surface, surface, context)) {
        ALOGE("[EGL] elgMakeCurrent() failed (new)\n");
        eglDestroyContext(display, context);
        eglDestroySurface(display, surface);
        eglTerminate(display);
        return EGL_FALSE;
    }


#if 0
#if defined(__ANDROID__)
    {
        const char *extensions = (const char *) glGetString(GL_EXTENSIONS);
        if (extensions) {
            char *dup_extensions = strdup(extensions);
            if (dup_extensions) {
                char *brk = NULL;
                char *ext = strtok_r(dup_extensions, " ", &brk);
                while (ext) {
                    if (0 == strcmp(ext, "GL_EXT_texture_rg"))
                        egl->gles2_extensions[IJK_GLES2__GL_EXT_texture_rg] = 1;

                    ext = strtok_r(NULL, " ", &brk);
                }

                free(dup_extensions);
            }
        }
    }
#elif defined(__APPLE__)
    egl->gles2_extensions[IJK_GLES2__GL_EXT_texture_rg] = 1;
#endif

    ALOGI("[EGL] GLES2 extensions begin:\n");
    ALOGI("[EGL]     GL_EXT_texture_rg: %d\n", egl->gles2_extensions[IJK_GLES2__GL_EXT_texture_rg]);
    ALOGI("[EGL] GLES2 extensions end.\n");
#endif

    IJK_GLES2_Renderer_setupGLES();

    /* Adreno 203 can crash during swap; Adreno 205 can report
     * EGL_BAD_CONTEXT when rebinding after the first frame. */
    if (!egl->opaque->retain_context) {
        const char *renderer = (const char *)glGetString(GL_RENDERER);
        if (renderer && (!strcmp(renderer, "Adreno (TM) 203") ||
                         !strcmp(renderer, "Adreno (TM) 205"))) {
            egl->opaque->retain_context = 1;
            ALOGI("[EGL] retaining video context on %s", renderer);
        }
    }

    egl->context = context;
    egl->surface = surface;
    egl->display = display;
    egl->opaque->output_format = output_format;
    egl->opaque->shared_surface = shared_surface;
    egl->opaque->shared_rect_logged = 0;
    ++egl->opaque->context_generation;
    return EGL_TRUE;
}

static EGLBoolean IJK_EGL_prepareRenderer(IJK_EGL* egl, SDL_VoutOverlay *overlay)
{
    assert(egl);
    assert(egl->opaque);

    IJK_EGL_Opaque *opaque = egl->opaque;

    if (!IJK_GLES2_Renderer_isValid(opaque->renderer) ||
        !IJK_GLES2_Renderer_isFormat(opaque->renderer, overlay->format)) {

        IJK_GLES2_Renderer_reset(opaque->renderer);
        IJK_GLES2_Renderer_freeP(&opaque->renderer);

        opaque->renderer = IJK_GLES2_Renderer_create(overlay);
        if (!opaque->renderer) {
            ALOGE("[EGL] Could not create render.");
            return EGL_FALSE;
        }

        if (!IJK_GLES2_Renderer_use(opaque->renderer)) {
            ALOGE("[EGL] Could not use render.");
            IJK_GLES2_Renderer_freeP(&opaque->renderer);
            return EGL_FALSE;
        }
    }

    /* A fixed-size legacy SurfaceView can still be resized by Android. Check
     * periodically, without querying the EGL driver twice on every frame. */
    if (!opaque->fixed_size || !egl->width || !egl->height ||
        (++opaque->surface_size_frames & 7) == 0) {
        int previous_width = egl->width;
        int previous_height = egl->height;
        if (!IJK_EGL_updateSurfaceSize(egl)) {
            ALOGE("[EGL] Could not query the output surface size\n");
            return EGL_FALSE;
        }
        if (previous_width != egl->width || previous_height != egl->height) {
            glViewport(0, 0, egl->width, egl->height);
            IJK_GLES2_checkError_TRACE("glViewport");
        }
    }
    return EGL_TRUE;
}

static EGLBoolean IJK_EGL_display_internal(IJK_EGL* egl, SDL_VoutOverlay *overlay, SDL_Vout *vout)
{
    IJK_EGL_Opaque *opaque = egl->opaque;

    if (!IJK_EGL_prepareRenderer(egl, overlay)) {
        ALOGE("[EGL] IJK_EGL_prepareRenderer failed\n");
        return EGL_FALSE;
    }

#ifdef __ANDROID__
    int shared = vout && vout->shared_danmaku;
    if (shared) IJK_GLES2_Renderer_setVideoRect(opaque->renderer, vout->video_rect);
    if (shared && !opaque->shared_rect_logged) {
        const float *r = vout->video_rect;
        int x = (int)(r[0] * egl->width);
        int y = (int)((1.f - r[1] - r[3]) * egl->height);
        int w = FFMAX(1, (int)(r[2] * egl->width + .5f));
        int h = FFMAX(1, (int)(r[3] * egl->height + .5f));
        if (w != egl->width || h != egl->height) {
            ALOGI("BiliShared canvas=%dx%d video=%d,%d,%d,%d", egl->width, egl->height, x, y, w, h);
            opaque->shared_rect_logged = 1;
        }
    }
#endif
    if (!IJK_GLES2_Renderer_renderOverlay(opaque->renderer, overlay)) {
        ALOGE("[EGL] IJK_GLES2_render failed\n");
        return EGL_FALSE; 
    }

#ifdef __ANDROID__
    JNIEnv *env = NULL;
    if (shared && SDL_JNI_SetupThreadEnv(&env) == JNI_OK) {
        jboolean touched = (*env)->CallBooleanMethod(env, vout->shared_danmaku, vout->shared_danmaku_draw,
                (jlong)overlay->presentation_ms, (jint)egl->width, (jint)egl->height,
                (jint)opaque->context_generation);
        if ((*env)->ExceptionCheck(env)) {
            (*env)->ExceptionClear(env);
            touched = JNI_TRUE;
        }
        if (touched) {
            glDisable(GL_BLEND);
            glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
            glActiveTexture(GL_TEXTURE0);
            glUseProgram(opaque->renderer->program);
            glUniform1i(opaque->renderer->us2_sampler[0], 0);
            glUniform1i(opaque->renderer->us2_sampler[1], 1);
            glUniform1i(opaque->renderer->us2_sampler[2], 2);
            glVertexAttribPointer(opaque->renderer->av4_position, 2, GL_FLOAT, GL_FALSE, 0,
                                  opaque->renderer->vertices);
            glEnableVertexAttribArray(opaque->renderer->av4_position);
            glVertexAttribPointer(opaque->renderer->av2_texcoord, 2, GL_FLOAT, GL_FALSE, 0,
                                  opaque->renderer->texcoords);
            glEnableVertexAttribArray(opaque->renderer->av2_texcoord);
        }
    }
#endif
    Uint64 before_swap = SDL_GetTickHR();
#if IJK_BENCHMARK_PLAYBACK
    overlay->bench_render.swap_start = ijk_bench_stamp();
#endif
    EGLBoolean swapped = eglSwapBuffers(egl->display, egl->surface);
#if IJK_BENCHMARK_PLAYBACK
    overlay->bench_render.swap_end = ijk_bench_stamp();
#endif
    opaque->swap_ms += SDL_GetTickHR() - before_swap;

    return swapped;
}

static EGLBoolean display_with_vout(IJK_EGL *egl, EGLNativeWindowType window,
                                    SDL_VoutOverlay *overlay, unsigned int output_format, SDL_Vout *vout)
{
    EGLBoolean ret = EGL_FALSE;
    if (!egl)
        return EGL_FALSE;

    IJK_EGL_Opaque *opaque = egl->opaque;
    if (!opaque)
        return EGL_FALSE;

    Uint64 start = SDL_GetTickHR();
    int shared_surface = 0;
#ifdef __ANDROID__
    shared_surface = vout && vout->shared_danmaku;
#endif
    if (!IJK_EGL_makeCurrent(egl, window, overlay, output_format, shared_surface))
        return EGL_FALSE;

    opaque->render_tid = gettid();
    Uint64 bound = SDL_GetTickHR();
    Uint64 old_swap = opaque->swap_ms;
    ret = IJK_EGL_display_internal(egl, overlay, vout);
    Uint64 rendered = SDL_GetTickHR();
    if (!opaque->retain_context) {
        eglMakeCurrent(egl->display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        eglReleaseThread();
    }
    opaque->bind_ms += bound - start;
    opaque->render_ms += rendered - bound - (opaque->swap_ms - old_swap);
    opaque->unbind_ms += SDL_GetTickHR() - rendered;
    if (++opaque->frame_count == 60) {
        ALOGI("[EGL] 60 frames, ms bind=%u render=%u swap=%u unbind=%u",
              (unsigned)opaque->bind_ms, (unsigned)opaque->render_ms,
              (unsigned)opaque->swap_ms, (unsigned)opaque->unbind_ms);
        opaque->bind_ms = opaque->render_ms = opaque->swap_ms = opaque->unbind_ms = 0;
        opaque->frame_count = 0;
    }
    return ret;
}

EGLBoolean IJK_EGL_displayWithFormat(IJK_EGL *egl, EGLNativeWindowType window,
                                     SDL_VoutOverlay *overlay, unsigned int output_format)
{
    return display_with_vout(egl, window, overlay, output_format, NULL);
}

EGLBoolean IJK_EGL_displayWithVout(IJK_EGL *egl, EGLNativeWindowType window,
                                   SDL_VoutOverlay *overlay, SDL_Vout *vout)
{
    return display_with_vout(egl, window, overlay, vout->overlay_format, vout);
}

EGLBoolean IJK_EGL_display(IJK_EGL *egl, EGLNativeWindowType window, SDL_VoutOverlay *overlay)
{
    return IJK_EGL_displayWithFormat(egl, window, overlay, SDL_FCC__GLES2);
}

void IJK_EGL_releaseWindow(IJK_EGL* egl)
{
    if (!egl || !egl->opaque || !egl->opaque->renderer)
        return;

    IJK_EGL_terminate(egl);
}

void IJK_EGL_free(IJK_EGL *egl)
{
    if (!egl)
        return;

    IJK_EGL_terminate(egl);

    memset(egl, 0, sizeof(IJK_EGL));
    free(egl);
}

void IJK_EGL_freep(IJK_EGL **egl)
{
    if (!egl || !*egl)
        return;

    IJK_EGL_free(*egl);
    *egl = NULL;
}

static SDL_Class g_class = {
    .name = "EGL",
};

IJK_EGL *IJK_EGL_create()
{
    IJK_EGL *egl = (IJK_EGL*) mallocz(sizeof(IJK_EGL));
    if (!egl)
        return NULL;

    egl->opaque_class = &g_class;
    egl->opaque = mallocz(sizeof(IJK_EGL_Opaque));
    if (!egl->opaque) {
        free(egl);
        return NULL;
    }

    return egl;
}

#endif
