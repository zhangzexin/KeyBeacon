use crate::visual::{Frame, Strip};
use windows::{
    core::{s, Error, Interface, Result, PCSTR},
    Win32::{
        Foundation::*,
        Graphics::{
            Direct3D::{Fxc::D3DCompile, *},
            Direct3D11::*,
            DirectComposition::*,
            Dxgi::{Common::*, *},
        },
    },
};

pub struct Gpu {
    pub adapter: String,
    device: ID3D11Device,
    context: ID3D11DeviceContext,
    factory: IDXGIFactory2,
    composition: IDCompositionDevice,
    uniform: ID3D11Buffer,
}

pub struct Surface {
    _target: IDCompositionTarget,
    swap: IDXGISwapChain1,
    view: ID3D11RenderTargetView,
}

pub unsafe fn compile(entry: PCSTR, profile: PCSTR) -> Result<Vec<u8>> {
    let src = super::shader::EDGE;
    let mut blob = None;
    let mut errors = None;
    if let Err(e) = D3DCompile(
        src.as_ptr().cast(),
        src.len(),
        s!("edge.hlsl"),
        None,
        None,
        entry,
        profile,
        0,
        0,
        &mut blob,
        Some(&mut errors),
    ) {
        if let Some(b) = errors {
            return Err(Error::new(
                e.code(),
                String::from_utf8_lossy(std::slice::from_raw_parts(
                    b.GetBufferPointer().cast(),
                    b.GetBufferSize(),
                )),
            ));
        }
        return Err(e);
    }
    let b = blob.unwrap();
    Ok(std::slice::from_raw_parts(b.GetBufferPointer().cast(), b.GetBufferSize()).to_vec())
}
// Retain only the tiny CPU bytecode between switches, never an idle D3D
// device or swap chain. The first load remains behind the fullscreen gate.
fn shader_bytes(vertex: bool) -> Result<&'static [u8]> {
    static VERTEX: std::sync::OnceLock<Vec<u8>> = std::sync::OnceLock::new();
    static PIXEL: std::sync::OnceLock<Vec<u8>> = std::sync::OnceLock::new();
    let slot = if vertex { &VERTEX } else { &PIXEL };
    if slot.get().is_none() {
        let code = unsafe {
            if vertex { compile(s!("vs"), s!("vs_4_0"))? }
            else { compile(s!("ps"), s!("ps_4_0"))? }
        };
        let _ = slot.set(code);
    }
    Ok(slot.get().unwrap())
}

impl Gpu {
    pub unsafe fn new() -> Result<Self> {
        let (mut device, mut context) = (None, None);
        // Let DXGI choose the low-power adapter on hybrid desktops. Older Windows
        // builds can still create a hardware device on the default display adapter.
        let adapter = CreateDXGIFactory1::<IDXGIFactory6>()
            .ok()
            .and_then(|factory| {
                factory
                    .EnumAdapterByGpuPreference::<IDXGIAdapter1>(
                        0,
                        DXGI_GPU_PREFERENCE_MINIMUM_POWER,
                    )
                    .ok()
            })
            .filter(|a| a.GetDesc1().is_ok_and(|d|
                d.Flags & DXGI_ADAPTER_FLAG_SOFTWARE.0 as u32 == 0))
            .and_then(|a| a.cast::<IDXGIAdapter>().ok());
        D3D11CreateDevice(
            adapter.as_ref(),
            if adapter.is_some() {
                D3D_DRIVER_TYPE_UNKNOWN
            } else {
                D3D_DRIVER_TYPE_HARDWARE
            },
            HMODULE::default(),
            D3D11_CREATE_DEVICE_BGRA_SUPPORT,
            Some(&[
                D3D_FEATURE_LEVEL_11_0,
                D3D_FEATURE_LEVEL_10_1,
                D3D_FEATURE_LEVEL_10_0,
            ]),
            D3D11_SDK_VERSION,
            Some(&mut device),
            None,
            Some(&mut context),
        )?;
        let device = device.unwrap();
        let context = context.unwrap();
        let dxgi: IDXGIDevice = device.cast()?;
        let hardware = dxgi.GetAdapter()?;
        let adapter = String::from_utf16_lossy(&hardware.GetDesc()?.Description)
            .trim_end_matches('\0')
            .to_string();
        let factory = hardware.GetParent()?;
        let composition = DCompositionCreateDevice(&dxgi)?;
        let (mut vs, mut ps, mut buffer) = (None, None, None);
        device.CreateVertexShader(shader_bytes(true)?, None, Some(&mut vs))?;
        device.CreatePixelShader(shader_bytes(false)?, None, Some(&mut ps))?;
        device.CreateBuffer(
            &D3D11_BUFFER_DESC {
                ByteWidth: std::mem::size_of::<Frame>() as u32,
                Usage: D3D11_USAGE_DEFAULT,
                BindFlags: D3D11_BIND_CONSTANT_BUFFER.0 as u32,
                ..Default::default()
            },
            None,
            Some(&mut buffer),
        )?;
        context.IASetPrimitiveTopology(D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        context.VSSetShader(vs.as_ref(), None);
        context.PSSetShader(ps.as_ref(), None);
        context.PSSetConstantBuffers(0, Some(std::slice::from_ref(&buffer)));
        Ok(Self {
            adapter,
            device,
            context,
            factory,
            composition,
            uniform: buffer.unwrap(),
        })
    }

    pub unsafe fn surface(&self, hwnd: HWND, s: Strip) -> Result<Surface> {
        let swap = self.factory.CreateSwapChainForComposition(
            &self.device,
            &DXGI_SWAP_CHAIN_DESC1 {
                Width: s.w as u32,
                Height: s.h as u32,
                Format: DXGI_FORMAT_B8G8R8A8_UNORM,
                SampleDesc: DXGI_SAMPLE_DESC {
                    Count: 1,
                    Quality: 0,
                },
                BufferUsage: DXGI_USAGE_RENDER_TARGET_OUTPUT,
                BufferCount: 2,
                Scaling: DXGI_SCALING_STRETCH,
                SwapEffect: DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL,
                AlphaMode: DXGI_ALPHA_MODE_PREMULTIPLIED,
                ..Default::default()
            },
            None,
        )?;
        let back: ID3D11Texture2D = swap.GetBuffer(0)?;
        let mut view = None;
        self.device
            .CreateRenderTargetView(&back, None, Some(&mut view))?;
        let target = self.composition.CreateTargetForHwnd(hwnd, true)?;
        let root = self.composition.CreateVisual()?;
        root.SetContent(&swap)?;
        target.SetRoot(&root)?;
        self.composition.Commit()?;
        Ok(Surface {
            _target: target,
            swap,
            view: view.unwrap(),
        })
    }

    pub unsafe fn present(&self, surface: &Surface, s: Strip, mut frame: Frame) -> Result<()> {
        frame.extent[2] = s.x as f32;
        frame.extent[3] = s.y as f32;
        self.context.UpdateSubresource(
            &self.uniform,
            0,
            None,
            std::ptr::from_ref(&frame).cast(),
            0,
            0,
        );
        self.context
            .OMSetRenderTargets(Some(&[Some(surface.view.clone())]), None);
        self.context.RSSetViewports(Some(&[D3D11_VIEWPORT {
            Width: s.w as f32,
            Height: s.h as f32,
            MaxDepth: 1.,
            ..Default::default()
        }]));
        self.context.Draw(3, 0);
        surface.swap.Present(0, DXGI_PRESENT(0)).ok()?;
        super::diagnostic::submitted();
        Ok(())
    }
}
