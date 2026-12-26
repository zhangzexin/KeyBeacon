pub mod panel;
use super::window::{Bitmap, Screen, Window};
use crate::visual::{rgb, spring, COLORS};
use windows::{
    core::{w, Result},
    Win32::{
        Foundation::*,
        Graphics::{
            Direct2D::{Common::*, *},
            DirectWrite::*,
            Dxgi::Common::DXGI_FORMAT_B8G8R8A8_UNORM,
        },
    },
};
use windows_numerics::{Matrix3x2, Vector2};

fn point(x: f32, y: f32) -> Vector2 {
    Vector2 { X: x, Y: y }
}
fn round(x: f32, y: f32, w: f32, h: f32, r: f32) -> D2D1_ROUNDED_RECT {
    D2D1_ROUNDED_RECT {
        rect: D2D_RECT_F {
            left: x,
            top: y,
            right: x + w,
            bottom: y + h,
        },
        radiusX: r,
        radiusY: r,
    }
}
fn circle(x: f32, y: f32, r: f32) -> D2D1_ELLIPSE {
    D2D1_ELLIPSE {
        point: point(x, y),
        radiusX: r,
        radiusY: r,
    }
}
fn color(hex: u32, a: f32) -> D2D1_COLOR_F {
    let [r, g, b] = rgb(hex);
    D2D1_COLOR_F { r, g, b, a }
}

struct Text {
    layout: IDWriteTextLayout,
    width: f32,
}
impl Text {
    unsafe fn new(factory: &IDWriteFactory, text: &str, size: f32, max: f32) -> Result<Self> {
        let weight = if size >= 12. {
            DWRITE_FONT_WEIGHT_SEMI_BOLD
        } else {
            DWRITE_FONT_WEIGHT_MEDIUM
        };
        let format = factory.CreateTextFormat(
            if text.is_ascii() {
                w!("Segoe UI")
            } else {
                w!("Microsoft YaHei UI")
            },
            None,
            weight,
            DWRITE_FONT_STYLE_NORMAL,
            DWRITE_FONT_STRETCH_NORMAL,
            size,
            w!("zh-CN"),
        )?;
        format.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP)?;
        format.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER)?;
        let ellipsis = factory.CreateEllipsisTrimmingSign(&format)?;
        format.SetTrimming(
            &DWRITE_TRIMMING {
                granularity: DWRITE_TRIMMING_GRANULARITY_CHARACTER,
                ..Default::default()
            },
            &ellipsis,
        )?;
        let layout = factory.CreateTextLayout(
            &text.encode_utf16().collect::<Vec<_>>(),
            &format,
            max,
            24.,
        )?;
        let mut metrics = DWRITE_TEXT_METRICS::default();
        layout.GetMetrics(&mut metrics)?;
        Ok(Self {
            layout,
            width: metrics.width.ceil().min(max),
        })
    }
}
pub struct Card {
    pub window: Window,
    glass: Option<Window>,
    pub image: Bitmap,
    target: ID2D1DCRenderTarget,
    solid: ID2D1SolidColorBrush,
    title: Text,
    machine: Text,
    name: Text,
    theme: usize,
    cx: f32,
    cy: f32,
    width: f32,
    height: f32,

    hud: bool,
    x: i32,
    y: i32,
}
impl Card {
    pub unsafe fn new(
        screen: &Screen,
        hud: bool,
        machine: &str,
        device: &str,
        theme: usize,
        acrylic: bool,
    ) -> Result<Self> {
        let factory: ID2D1Factory = D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, None)?;
        let write: IDWriteFactory = DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED)?;
        let title = Text::new(&write, "键盘已切入", 16., 210.)?;
        let machine = Text::new(&write, machine, if hud { 12. } else { 13. }, 158.)?;
        let name = Text::new(&write, device, 11.5, if hud { 120. } else { 150. })?;
        let width = if hud {
            (machine.width + name.width + 106.).max(232.)
        } else {
            machine.width + name.width + 111.
        };
        let height = if hud { 188. } else { 36. };
        let pad = if hud { 32. } else { 24. };
        let scale = screen.dpi;
        let px = |v: f32| (v * scale).round() as i32;
        let image = Bitmap::new(px(width + 2. * pad), px(height + 2. * pad))?;
        let bounds = screen.work;
        let x = (bounds.left + bounds.right - image.w) / 2;
        let y = if hud {
            (bounds.top + bounds.bottom - image.h) / 2
        } else {
            bounds.top + px(6. - pad)
        };
        let glass = if acrylic {
            Window::glass(
                x + px(pad),
                y + px(pad),
                px(width),
                px(height),
                px(if hud { 26. } else { 18. }),
            )
            .ok()
        } else {
            None
        };
        let window = Window::new(x, y, image.w, image.h, false)?;
        let target = factory.CreateDCRenderTarget(&D2D1_RENDER_TARGET_PROPERTIES {
            r#type: D2D1_RENDER_TARGET_TYPE_SOFTWARE,
            pixelFormat: D2D1_PIXEL_FORMAT {
                format: DXGI_FORMAT_B8G8R8A8_UNORM,
                alphaMode: D2D1_ALPHA_MODE_PREMULTIPLIED,
            },
            dpiX: 96. * scale,
            dpiY: 96. * scale,
            ..Default::default()
        })?;
        target.BindDC(
            image.dc,
            &RECT {
                left: 0,
                top: 0,
                right: image.w,
                bottom: image.h,
            },
        )?;
        target.SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
        let solid = target.CreateSolidColorBrush(&color(0, 0.), None)?;
        Ok(Self {
            window,
            glass,
            image,
            target,
            solid,
            title,
            machine,
            name,
            theme,
            cx: width / 2. + pad,
            cy: height / 2. + pad,
            width,
            height,
            hud,
            x,
            y,
        })
    }

    unsafe fn ink(&self, hex: u32, a: f32) -> &ID2D1SolidColorBrush {
        self.solid.SetColor(&color(hex, a));
        &self.solid
    }
    unsafe fn gradient(
        &self,
        from: Vector2,
        to: Vector2,
        colors: &[(u32, f32)],
    ) -> Result<ID2D1LinearGradientBrush> {
        let stops: Vec<_> = colors
            .iter()
            .enumerate()
            .map(|(i, &(n, a))| D2D1_GRADIENT_STOP {
                position: i as f32 / (colors.len() - 1) as f32,
                color: color(n, a),
            })
            .collect();
        let collection = self.target.CreateGradientStopCollection(
            &stops,
            D2D1_GAMMA_2_2,
            D2D1_EXTEND_MODE_CLAMP,
        )?;
        self.target.CreateLinearGradientBrush(
            &D2D1_LINEAR_GRADIENT_BRUSH_PROPERTIES {
                startPoint: from,
                endPoint: to,
            },
            None,
            &collection,
        )
    }

    unsafe fn label(&self, t: &Text, x: f32, y: f32, a: f32) {
        self.target.DrawTextLayout(
            point(x, y - 12.),
            &t.layout,
            self.ink(0xffffff, a),
            D2D1_DRAW_TEXT_OPTIONS_NONE,
        );
    }
    unsafe fn keyboard(&self, x: f32, y: f32, width: f32, colors: &[(u32, f32)]) -> Result<()> {
        let unit = width / 40.;
        let left = x - width / 2.;
        let top = y - 13. * unit;
        let fill = self.gradient(
            point(left, top),
            point(left + width, y + 13. * unit),
            colors,
        )?;
        self.target
            .FillRoundedRectangle(&round(left, top, width, 26. * unit, 4. * unit), &fill);
        let keys = self.ink(0x101921, 0.96);
        for row in 0..3 {
            for col in 0..7 {
                self.target.FillRoundedRectangle(
                    &round(
                        left + (3.6 + col as f32 * 5.) * unit,
                        top + (3.8 + row as f32 * 5.) * unit,
                        3. * unit,
                        3. * unit,
                        0.6 * unit,
                    ),
                    keys,
                );
            }
        }
        self.target.FillRoundedRectangle(
            &round(
                left + 8. * unit,
                top + 19.5 * unit,
                24. * unit,
                2.8 * unit,
                unit,
            ),
            keys,
        );
        Ok(())
    }

    unsafe fn draw(&self, age: f32, k: f32) -> Result<()> {
        let (w, h, cx, cy) = (self.width, self.height, self.cx, self.cy);
        let (primary, secondary) = COLORS[self.theme];
        let colors = if self.theme == 5 {
            vec![
                (0x30D158, 1.),
                (0x00C7BE, 1.),
                (0x0A84FF, 1.),
                (0xBF5AF2, 1.),
            ]
        } else {
            vec![(primary, 1.), (secondary, 1.)]
        };
        let hud = self.hud;
        let zoom = 1. - (1. - k) * if hud { 0.12 } else { 0.1 };
        let rise = if hud { 0. } else { -14. * (1. - k) };
        let dc = &self.target;
        dc.SetTransform(&Matrix3x2 {
            M11: zoom,
            M22: zoom,
            M31: cx * (1. - zoom),
            M32: cy * (1. - zoom) + rise,
            ..Default::default()
        });
        dc.Clear(Some(&color(0, 0.)));
        let (x, y, r) = (cx - w / 2., cy - h / 2., if hud { 26. } else { 18. });
        for i in (1..=16).rev() {
            let u = i as f32 / 16.;
            let a = if hud { 24. } else { 14. } * u;
            dc.FillRoundedRectangle(
                &round(
                    x - a,
                    y - a + if hud { 12. } else { 6. },
                    w + 2. * a,
                    h + 2. * a,
                    r + a,
                ),
                self.ink(0, 0.032 * (1. - u)),
            );
            if !hud {
                dc.FillRoundedRectangle(
                    &round(x - a, y - a + 2., w + 2. * a, h + 2. * a, r + a),
                    self.ink(primary, 0.02 * (1. - u)),
                );
            }
        }
        let bounds = round(x, y, w, h, r);
        let opacity = if self.glass.is_some() {
            if hud {
                0.58
            } else {
                0.68
            }
        } else {
            0.91
        };
        dc.FillRoundedRectangle(
            &bounds,
            self.ink(if self.glass.is_some() { 0 } else { 0x13171B }, opacity),
        );
        let shine = self.gradient(
            point(x, y),
            point(x, y + h),
            &[
                (0xffffff, if hud { 0.1 } else { 0.08 }),
                (primary, if hud { 0.08 } else { 0.10 }),
                (0, 0.1),
            ],
        )?;
        dc.FillRoundedRectangle(&bounds, &shine);
        let outline = if hud {
            self.gradient(
                point(x, y),
                point(x + w, y + h),
                &[(0xffffff, 0.36), (primary, 0.35), (0xffffff, 0.08)],
            )?
        } else {
            let brush = self.gradient(point(x, y), point(x + w, y + h), &colors)?;
            brush.SetOpacity(0.55);
            brush
        };
        dc.DrawRoundedRectangle(
            &round(x + 0.5, y + 0.5, w - 1., h - 1., r - 0.5),
            &outline,
            1.,
            None,
        );
        if hud {
            let iy = y + 63.;
            for i in (1..=24).rev() {
                dc.FillEllipse(
                    &circle(cx, iy, 8. + i as f32 * 1.4),
                    self.ink(primary, 0.017),
                );
            }
            dc.DrawEllipse(&circle(cx, iy, 30.5), self.ink(primary, 0.35), 1., None);
            self.keyboard(
                cx,
                iy,
                40. * (0.72 + 0.28 * spring(age, 0.42, 0.65)),
                &colors,
            )?;
            self.label(&self.title, cx - self.title.width * 0.5, y + 126., 1.);
            let chip = self.machine.width + self.name.width + 52.;
            let left = cx - chip / 2.;
            let bottom = y + 157.;
            dc.FillRoundedRectangle(
                &round(left, bottom - 11., chip, 22., 11.),
                self.ink(0xffffff, 0.12),
            );
            dc.FillEllipse(&circle(left + 14., bottom, 3.25), self.ink(primary, 1.));
            self.label(&self.machine, left + 23., bottom, 0.95);
            dc.FillEllipse(
                &circle(left + 31. + self.machine.width, bottom, 1.15),
                self.ink(0xffffff, 0.45),
            );
            self.label(&self.name, left + 40. + self.machine.width, bottom, 0.75);
        } else {
            let pulse = 1. - (1. - (age / 1.9).fract()).powi(2);
            let bx = x + 25.;
            dc.FillEllipse(
                &circle(bx, cy, 9. * (0.72 + 0.53 * pulse)),
                self.ink(primary, 0.272 * (1. - pulse)),
            );
            for i in 0..8 {
                dc.FillEllipse(
                    &circle(bx, cy, 4. + i as f32 * 0.8),
                    self.ink(primary, 0.075),
                );
            }
            dc.FillEllipse(
                &circle(bx, cy, 4.),
                &self.gradient(point(bx - 4., cy - 4.), point(bx + 4., cy + 4.), &colors)?,
            );
            self.keyboard(x + 54., cy, 20., &colors)?;
            self.label(&self.machine, x + 74., cy, 1.);
            let sep = x + 84. + self.machine.width;
            dc.FillRoundedRectangle(&round(sep, cy - 6., 1., 12., 0.), self.ink(0xffffff, 0.24));
            self.label(&self.name, sep + 11., cy, 0.74);
        }
        Ok(())
    }
    pub unsafe fn paint(&self, age: f32, fade: f32) -> Result<()> {
        let k = spring(age, if self.hud { 0.36 } else { 0.42 }, 0.78) * fade;
        self.target.BeginDraw();
        let draw = self.draw(age, k);
        self.target.EndDraw(None, None)?;
        draw?;
        if let Some(glass) = &self.glass {
            if age > 0.24 && fade >= 1. {
                use windows::Win32::UI::WindowsAndMessaging::*;
                if !IsWindowVisible(glass.0).as_bool() {
                    self.window.show();
                    SetWindowPos(
                        glass.0,
                        Some(self.window.0),
                        0,
                        0,
                        0,
                        0,
                        SWP_SHOWWINDOW | SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE,
                    )?;
                }
            } else {
                let _ = windows::Win32::UI::WindowsAndMessaging::ShowWindow(
                    glass.0,
                    windows::Win32::UI::WindowsAndMessaging::SW_HIDE,
                );
            }
        }
        self.image.present(&self.window, self.x, self.y, k)
    }
}
impl Card {
    pub fn has_glass(&self) -> bool {
        self.glass.is_some()
    }
    pub fn center(&self) -> POINT {
        POINT {
            x: self.x + self.image.w / 2,
            y: self.y + self.image.h / 2,
        }
    }
    pub fn composite(&mut self, dst: &mut Bitmap, x: i32, y: i32) {
        let width = self.image.w;
        dst.blend(self.image.pixels(), width, self.x - x, self.y - y);
    }
}
