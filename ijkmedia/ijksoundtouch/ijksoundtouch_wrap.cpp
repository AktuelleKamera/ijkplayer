/*
 * Copyright (c) 2017 Bilibili
 * copyright (c) 2017 Raymond Zheng <raymondzheng1412@gmail.com>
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

#include "SoundTouch.h"
#include "ijksoundtouch_wrap.h"
#include <errno.h>

static_assert(sizeof(soundtouch::SAMPLETYPE) == sizeof(int16_t), "IJK requires S16 SoundTouch");

void *ijk_soundtouch_create(void)
{
    return new soundtouch::SoundTouch();
}

int ijk_soundtouch_translate(void *handle, int16_t *data, float speed, float pitch,
                             int input_frames, int output_capacity_bytes,
                             int channels, int sample_rate)
{
    if (!handle || !data || channels < 1 || channels > SOUNDTOUCH_MAX_CHANNELS ||
        sample_rate < 1 || input_frames < 0 || !(speed > 0) || !(pitch > 0))
        return -EINVAL;
    const int frame_bytes = channels * sizeof(int16_t);
    const int capacity_frames = output_capacity_bytes / frame_bytes;
    if (capacity_frames < 1 || input_frames > capacity_frames)
        return -EINVAL;

    soundtouch::SoundTouch *st = static_cast<soundtouch::SoundTouch *>(handle);
    st->setPitch(pitch);
    st->setRate(speed);
    st->setSampleRate(sample_rate);
    st->setChannels(channels);
    st->putSamples(data, input_frames);
    return st->receiveSamples(data, capacity_frames) * frame_bytes;
}

void ijk_soundtouch_destroy(void *handle)
{
    delete static_cast<soundtouch::SoundTouch *>(handle);
}
