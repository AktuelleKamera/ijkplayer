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

#include "internal.h"
#include <string.h>

static GLboolean yuv420p_use(IJK_GLES2_Renderer *renderer)
{
    ALOGI("use render yuv420p\n");
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);

    glUseProgram(renderer->program);            IJK_GLES2_checkError_TRACE("glUseProgram");

    if (0 == renderer->plane_textures[0])
        glGenTextures(3, renderer->plane_textures);

    for (int i = 0; i < 3; ++i) {
        glActiveTexture(GL_TEXTURE0 + i);
        glBindTexture(GL_TEXTURE_2D, renderer->plane_textures[i]);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameterf(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameterf(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glUniform1i(renderer->us2_sampler[i], i);
    }

    glUniformMatrix3fv(renderer->um3_color_conversion, 1, GL_FALSE, IJK_GLES2_getColorMatrix_bt709());

    return GL_TRUE;
}

static GLsizei pot_size(GLsizei n, GLsizei max_texture_size)
{
    GLsizei size = 1;
    while (size < n && size <= max_texture_size / 2)
        size <<= 1;
    return size >= n ? size : 0;
}

struct IJK_GLES2_Renderer_Opaque {
    uint8_t *upload;
    size_t capacity;
    GLsizei width[3];
    GLsizei height[3];
    GLint right_edge_uniform;
    GLfloat luma_right, chroma_right;
    int supports_npot;
    GLint max_texture_size;
    GLsizei second_width[3], second_height[3];
    unsigned next_texture_set;
};

static void yuv420p_destroy(IJK_GLES2_Renderer *renderer)
{
    free(renderer->opaque->upload);
    free(renderer->opaque);
}

static GLsizei yuv420p_getBufferWidth(IJK_GLES2_Renderer *renderer, SDL_VoutOverlay *overlay)
{
    if (!overlay)
        return 0;

    return overlay->pitches[0];
}

static GLboolean yuv420p_uploadTexture(IJK_GLES2_Renderer *renderer, SDL_VoutOverlay *overlay)
{
    if (!renderer || !overlay || overlay->planes != 3 ||
        overlay->w <= 0 || overlay->h <= 0)
        return GL_FALSE;

    IJK_GLES2_Renderer_Opaque *opaque = renderer->opaque;
    if (!opaque || opaque->max_texture_size <= 0 ||
        overlay->w > opaque->max_texture_size ||
        overlay->h > opaque->max_texture_size)
        return GL_FALSE;

    static int s_last_log_w = -1, s_last_log_h = -1;
    static int s_last_log_p0 = -1, s_last_log_p1 = -1, s_last_log_p2 = -1;
    if (overlay->w != s_last_log_w || overlay->h != s_last_log_h
            || overlay->pitches[0] != s_last_log_p0
            || overlay->pitches[1] != s_last_log_p1
            || overlay->pitches[2] != s_last_log_p2) {
        s_last_log_w = overlay->w;
        s_last_log_h = overlay->h;
        s_last_log_p0 = overlay->pitches[0];
        s_last_log_p1 = overlay->pitches[1];
        s_last_log_p2 = overlay->pitches[2];
        ALOGD("GLES2 lum pad-h fmt=%.4s(%x) w=%d h=%d pitch=%d/%d/%d ph=%d",
              (const char *)&overlay->format, overlay->format,
              overlay->w, overlay->h,
              overlay->pitches[0], overlay->pitches[1], overlay->pitches[2],
              pot_size(overlay->h, opaque->max_texture_size));
    }

    int planes[3] = { 0, 1, 2 };
    switch (overlay->format) {
        case SDL_FCC_I420:
            break;
        case SDL_FCC_YV12:
            planes[1] = 2;
            planes[2] = 1;
            break;
        default:
            ALOGE("[yuv420p] unexpected format %x\n", overlay->format);
            return GL_FALSE;
    }

    const int src_w[3] = { overlay->w, (overlay->w + 1) / 2, (overlay->w + 1) / 2 };
    const int src_h[3] = { overlay->h, (overlay->h + 1) / 2, (overlay->h + 1) / 2 };
    GLsizei *width = opaque->width;
    GLsizei *height = opaque->height;
    const GLuint *textures = NULL;
    int texture_ring = overlay->w >= 3840 && overlay->h >= 2160;
#if IJK_BENCHMARK_PLAYBACK
    texture_ring |= overlay->bench_render.texture_ring;
#endif
    if (texture_ring) {
        if (!renderer->bench_second_textures[0]) {
            glGenTextures(3, renderer->bench_second_textures);
            for (int i = 0; i < 3; ++i) {
                glActiveTexture(GL_TEXTURE0 + i);
                glBindTexture(GL_TEXTURE_2D, renderer->bench_second_textures[i]);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
            }
            ALOGI("[yuv420p] 4K texture_sets=2");
        }
        if (opaque->next_texture_set) {
            width = opaque->second_width;
            height = opaque->second_height;
            textures = renderer->bench_second_textures;
        } else {
            textures = renderer->plane_textures;
        }
        opaque->next_texture_set ^= 1;
    }
    const GLenum format = GL_LUMINANCE;
    const int luma_pitch = overlay->pitches[0];
    const int chroma_pitch = overlay->pitches[1];
    const int direct = opaque->supports_npot &&
                        !(overlay->h & 1) && !(overlay->w & 1) &&
                        luma_pitch >= overlay->w && chroma_pitch * 2 == luma_pitch &&
                        chroma_pitch == overlay->pitches[2];
    const GLfloat luma_right = direct ? (src_w[0] - 0.5f) / luma_pitch : 1.0f;
    const GLfloat chroma_right = direct ? (src_w[1] - 0.5f) / chroma_pitch : 1.0f;
    if (luma_right != opaque->luma_right || chroma_right != opaque->chroma_right) {
        glUniform2f(opaque->right_edge_uniform, luma_right, chroma_right);
        opaque->luma_right = luma_right;
        opaque->chroma_right = chroma_right;
    }

    for (int i = 0; i < 3; ++i) {
        int plane = planes[i];
        GLsizei tex_w = overlay->pitches[plane];
        GLsizei tex_h = direct ? src_h[i] : pot_size(src_h[i], opaque->max_texture_size);
        if (tex_w < src_w[i] || tex_w > opaque->max_texture_size || tex_h <= 0 ||
            tex_h > opaque->max_texture_size || !overlay->pixels[plane])
            return GL_FALSE;
        const int resize = width[i] != tex_w || height[i] != tex_h;
        // Linear filtering only reaches the first row beyond the active image.
        const int upload_h = resize ? tex_h : src_h[i] + (src_h[i] < tex_h);
        const uint8_t *src = overlay->pixels[plane];
        glActiveTexture(GL_TEXTURE0 + i);
        if (textures)
            glBindTexture(GL_TEXTURE_2D, textures[i]);
        if (!resize && (direct || tex_w == src_w[i])) {
            glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, tex_w, src_h[i],
                            format, GL_UNSIGNED_BYTE, src);
            if (upload_h > src_h[i]) {
                const uint8_t *last_row = src + (size_t)(src_h[i] - 1) * tex_w;
                glTexSubImage2D(GL_TEXTURE_2D, 0, 0, src_h[i], tex_w, 1,
                                format, GL_UNSIGNED_BYTE, last_row);
            }
            continue;
        }
        const uint8_t *pixels = src;
        size_t need = (size_t)tex_w * upload_h;

        if (!direct && (tex_w != src_w[i] || upload_h != src_h[i]) && opaque->capacity < need) {
            uint8_t *p = realloc(opaque->upload, need);
            if (!p) {
                ALOGE("GLES2 POT allocation failed: %u", (unsigned)need);
                return GL_FALSE;
            }
            opaque->upload = p;
            opaque->capacity = need;
        }

        if (!direct && (tex_w != src_w[i] || upload_h != src_h[i])) {
            uint8_t *dst = opaque->upload;
            if (tex_w == src_w[i]) {
                memcpy(dst, src, (size_t)src_h[i] * tex_w);
            } else {
                /* The decoder and texture use the same pitch. Copy the plane
                 * in one pass, then extend its right edge for linear filtering.
                 * The final source row need only contain the visible pixels. */
                memcpy(dst, src, (size_t)(src_h[i] - 1) * tex_w + src_w[i]);
                for (int y = 0; y < src_h[i]; ++y) {
                    uint8_t *row = dst + (size_t)y * tex_w;
                    memset(row + src_w[i], row[src_w[i] - 1], tex_w - src_w[i]);
                }
            }
            const uint8_t *last_row = dst + (size_t)(src_h[i] - 1) * tex_w;
            for (int y = src_h[i]; y < upload_h; ++y)
                memcpy(dst + (size_t)y * tex_w, last_row, tex_w);
            pixels = dst;
        }

        if (!resize) {
            glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, tex_w, upload_h,
                            format, GL_UNSIGNED_BYTE, pixels);
        } else {
            glTexImage2D(GL_TEXTURE_2D,
                     0,
                     format,
                     tex_w,
                     tex_h,
                     0,
                     format,
                     GL_UNSIGNED_BYTE,
                       pixels);
            width[i] = tex_w;
            height[i] = tex_h;
        }
    }

    renderer->texcoords[1] = (GLfloat)overlay->h / height[0];
    renderer->texcoords[3] = renderer->texcoords[1];
    renderer->texcoords[5] = 0.0f;
    renderer->texcoords[7] = 0.0f;

    return GL_TRUE;
}

IJK_GLES2_Renderer *IJK_GLES2_Renderer_create_yuv420p()
{
    IJK_GLES2_Renderer *renderer = IJK_GLES2_Renderer_create_base(IJK_GLES2_getFragmentShader_yuv420p());
    if (!renderer)
        goto fail;
    renderer->opaque = calloc(1, sizeof(*renderer->opaque));
    if (!renderer->opaque)
        goto fail;
    renderer->func_destroy = yuv420p_destroy;
    const char *extensions = (const char *)glGetString(GL_EXTENSIONS);
    renderer->opaque->supports_npot = extensions && strstr(extensions, "GL_OES_texture_npot");
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, &renderer->opaque->max_texture_size);
    if (renderer->opaque->max_texture_size <= 0) {
        ALOGE("[yuv420p] invalid GL_MAX_TEXTURE_SIZE=%d", renderer->opaque->max_texture_size);
        goto fail;
    }
    ALOGI("[yuv420p] GL_MAX_TEXTURE_SIZE=%d NPOT=%d",
          renderer->opaque->max_texture_size, renderer->opaque->supports_npot);
    renderer->opaque->right_edge_uniform = glGetUniformLocation(renderer->program, "um2_RightEdge");

    renderer->us2_sampler[0] = glGetUniformLocation(renderer->program, "us2_SamplerX"); IJK_GLES2_checkError_TRACE("glGetUniformLocation(us2_SamplerX)");
    renderer->us2_sampler[1] = glGetUniformLocation(renderer->program, "us2_SamplerY"); IJK_GLES2_checkError_TRACE("glGetUniformLocation(us2_SamplerY)");
    renderer->us2_sampler[2] = glGetUniformLocation(renderer->program, "us2_SamplerZ"); IJK_GLES2_checkError_TRACE("glGetUniformLocation(us2_SamplerZ)");

    renderer->um3_color_conversion = glGetUniformLocation(renderer->program, "um3_ColorConversion"); IJK_GLES2_checkError_TRACE("glGetUniformLocation(um3_ColorConversionMatrix)");

    renderer->func_use            = yuv420p_use;
    renderer->func_getBufferWidth = yuv420p_getBufferWidth;
    renderer->func_uploadTexture  = yuv420p_uploadTexture;

    return renderer;
fail:
    IJK_GLES2_Renderer_free(renderer);
    return NULL;
}
