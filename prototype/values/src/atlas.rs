//! The "atlas" glyph step: swash rasterises with slight (vertical) hinting at four horizontal subpixel
//! positions, and unhinted with mips for when the camera is away from rest. Colour emoji live here too.
use crate::text::Face;
use std::collections::HashMap;
use swash::scale::{Render, ScaleContext, Source, StrikeWith, image::Content};
use swash::zeno::{Angle, Format, Transform, Vector};

pub const MASK_SIZE: u32 = 2048;
pub const COLOUR_SIZE: u32 = 1024;
pub const MIPS: u32 = 3;
const PAD: u32 = 4; // one texel at the last mip level

#[derive(Clone, Copy)]
pub struct Slot {
    /// Place of the bitmap (with one empty texel around it) in the atlas.
    pub x: u32,
    pub y: u32,
    pub w: u32,
    pub h: u32,
    /// From the pen position to the bitmap's top left, px at the raster size.
    pub left: i32,
    pub top: i32,
    pub colour: bool,
}

pub struct Upload {
    pub colour: bool,
    pub level: u32,
    pub x: u32,
    pub y: u32,
    pub w: u32,
    pub h: u32,
    pub data: Vec<u8>,
}

#[derive(Default)]
struct Shelf {
    x: u32,
    y: u32,
    h: u32,
}
impl Shelf {
    fn place(&mut self, w: u32, h: u32, size: u32) -> Option<(u32, u32)> {
        if self.x + w > size {
            (self.x, self.y, self.h) = (0, self.y + self.h, 0);
        }
        if w > size || self.y + h > size {
            return None;
        }
        let at = (self.x, self.y);
        self.x += w;
        self.h = self.h.max(h);
        Some(at)
    }
}

#[derive(Default)]
pub struct Atlas {
    scale: ScaleContext,
    map: HashMap<(u32, u16, u32, u8, bool), Option<Slot>>,
    mask: Shelf,
    colour: Shelf,
    pub uploads: Vec<Upload>,
    /// Set when the atlas had to be emptied: the frame being built holds stale places and must be rebuilt.
    pub reset: bool,
}

impl Atlas {
    /// `bin` is the horizontal subpixel position in quarters of a pixel.
    pub fn get(&mut self, faces: &[Face], face: u32, id: u16, size: f32, bin: u8, hinted: bool) -> Option<Slot> {
        let key = (face, id, size.to_bits(), bin, hinted);
        if let Some(s) = self.map.get(&key) {
            return *s;
        }
        let slot = self.raster(&faces[face as usize], id, size, bin, hinted);
        self.map.insert(key, slot);
        slot
    }

    fn raster(&mut self, face: &Face, id: u16, size: f32, bin: u8, hinted: bool) -> Option<Slot> {
        let font = swash::FontRef::from_index(face.data.data.data(), face.data.index as usize)?;
        let mut scaler = self.scale.builder(font).size(size).hint(hinted).normalized_coords(face.coords.iter()).build();
        let image = Render::new(&[Source::ColorOutline(0), Source::ColorBitmap(StrikeWith::BestFit), Source::Outline])
            .format(Format::Alpha)
            .offset(Vector::new(bin as f32 * 0.25, 0.0))
            .embolden(if face.embolden { size * 0.02 } else { 0.0 })
            .transform((face.skew != 0.0).then(|| Transform::skew(Angle::from_degrees(face.skew), Angle::from_degrees(0.0))))
            .render(&mut scaler, id)?;
        let p = image.placement;
        if p.width == 0 || p.height == 0 {
            return None;
        }
        let colour = image.content == Content::Color;
        let bpp = if colour { 4 } else { 1 };
        let round = |v: u32| v.div_ceil(PAD) * PAD;
        let (cw, ch) = (round(p.width + 2 * PAD), round(p.height + 2 * PAD));
        let full = if colour { COLOUR_SIZE } else { MASK_SIZE };
        let shelf = if colour { &mut self.colour } else { &mut self.mask };
        let Some((cx, cy)) = shelf.place(cw, ch, full) else {
            if cw > full || ch > full {
                return None;
            }
            (self.mask, self.colour, self.reset) = (Shelf::default(), Shelf::default(), true);
            self.map.clear();
            return None;
        };
        let mut cell = vec![0u8; (cw * ch * bpp) as usize];
        for row in 0..p.height {
            let src = &image.data[(row * p.width * bpp) as usize..][..(p.width * bpp) as usize];
            let at = (((row + PAD) * cw + PAD) * bpp) as usize;
            cell[at..at + src.len()].copy_from_slice(src);
        }
        if colour {
            // premultiplied, so that filtering does not drag in the colour of empty texels
            for t in cell.as_chunks_mut::<4>().0 {
                let a = t[3] as u32;
                for c in &mut t[..3] {
                    *c = ((*c as u32 * a + 127) / 255) as u8;
                }
            }
        }
        let (mut w, mut h) = (cw, ch);
        for level in 0..MIPS {
            self.uploads.push(Upload { colour, level, x: cx >> level, y: cy >> level, w, h, data: cell.clone() });
            let (nw, nh) = (w / 2, h / 2);
            let mut next = vec![0u8; (nw.max(1) * nh.max(1) * bpp) as usize];
            if level + 1 < MIPS {
                for y in 0..nh {
                    for x in 0..nw {
                        for c in 0..bpp {
                            let t = |dx: u32, dy: u32| cell[(((y * 2 + dy) * w + x * 2 + dx) * bpp + c) as usize] as u32;
                            next[((y * nw + x) * bpp + c) as usize] = ((t(0, 0) + t(1, 0) + t(0, 1) + t(1, 1) + 2) / 4) as u8;
                        }
                    }
                }
            }
            (cell, w, h) = (next, nw, nh);
        }
        Some(Slot { x: cx + PAD - 1, y: cy + PAD - 1, w: p.width + 2, h: p.height + 2, left: p.left - 1, top: p.top + 1, colour })
    }
}
