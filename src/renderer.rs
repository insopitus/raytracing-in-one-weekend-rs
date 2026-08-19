//! Minimal wgpu renderer: owns every wgpu resource and presents frames
//! to the window surface.

use std::sync::Arc;

use winit::{dpi::PhysicalSize, window::Window};

/// A minimal wgpu renderer.
///
/// Owns all wgpu resources needed to present to the window's surface
/// (surface, device, queue, swapchain config and render pipeline) and
/// exposes [`draw`](Renderer::draw), [`clear`](Renderer::clear) and
/// [`resize`](Renderer::resize) to be driven from the event loop.
///
/// The pipeline currently just draws a fullscreen triangle with a
/// placeholder gradient; swap `shader.wgsl` (or the pipeline) with the
/// real raytracing pass when ready.
pub struct Renderer {
    surface: wgpu::Surface<'static>,
    device: wgpu::Device,
    queue: wgpu::Queue,
    config: wgpu::SurfaceConfiguration,
    pipeline: wgpu::RenderPipeline,
    clear_color: wgpu::Color,
}

impl Renderer {
    /// Initialize wgpu (instance, surface, adapter, device) and build the
    /// pipeline for the given window. Panics if no compatible GPU is found.
    pub fn new(window: Arc<Window>) -> Self {
        let size = window.inner_size();

        let instance =
            wgpu::Instance::new(wgpu::InstanceDescriptor::new_without_display_handle_from_env());
        let surface = instance
            .create_surface(window)
            .expect("failed to create surface");

        let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::default(),
            compatible_surface: Some(&surface),
            force_fallback_adapter: false,
            apply_limit_buckets: false,
        }))
        .expect("failed to find an adapter");

        let (device, queue) = pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor {
            label: Some("renderer device"),
            ..Default::default()
        }))
        .expect("failed to create device");

        let config = surface
            .get_default_config(&adapter, size.width.max(1), size.height.max(1))
            .expect("surface is not supported by this adapter");
        surface.configure(&device, &config);

        let pipeline = Self::create_pipeline(&device, config.format);

        Self {
            surface,
            device,
            queue,
            config,
            pipeline,
            clear_color: wgpu::Color {
                r: 0.1,
                g: 0.15,
                b: 0.25,
                a: 1.0,
            },
        }
    }

    /// Build the render pipeline for the given surface format.
    fn create_pipeline(device: &wgpu::Device, format: wgpu::TextureFormat) -> wgpu::RenderPipeline {
        let shader = device.create_shader_module(wgpu::include_wgsl!("shader.wgsl"));
        device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("renderer pipeline"),
            // No bind groups yet, so the default empty layout is fine.
            layout: None,
            vertex: wgpu::VertexState {
                module: &shader,
                entry_point: Some("vs_main"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                buffers: &[],
            },
            primitive: wgpu::PrimitiveState::default(),
            depth_stencil: None,
            multisample: wgpu::MultisampleState::default(),
            fragment: Some(wgpu::FragmentState {
                module: &shader,
                entry_point: Some("fs_main"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                targets: &[Some(wgpu::ColorTargetState {
                    format,
                    blend: Some(wgpu::BlendState::REPLACE),
                    write_mask: wgpu::ColorWrites::ALL,
                })],
            }),
            multiview_mask: None,
            cache: None,
        })
    }

    /// Current framebuffer size in physical pixels.
    pub fn size(&self) -> (u32, u32) {
        (self.config.width, self.config.height)
    }

    /// Reconfigure the surface for a new window size. Call this whenever
    /// the window is resized.
    pub fn resize(&mut self, size: PhysicalSize<u32>) {
        self.config.width = size.width.max(1);
        self.config.height = size.height.max(1);
        self.surface.configure(&self.device, &self.config);
    }

    /// The color the framebuffer is cleared to on each frame.
    pub fn clear_color(&self) -> wgpu::Color {
        self.clear_color
    }

    /// Clear the framebuffer to `color` and present it.
    pub fn clear(&mut self, color: wgpu::Color) {
        self.clear_color = color;
        self.present(false);
    }

    /// Render one frame and present it to the window.
    pub fn draw(&mut self) {
        self.present(true);
    }

    /// The wgpu device, e.g. to create additional GPU resources.
    pub fn device(&self) -> &wgpu::Device {
        &self.device
    }

    /// The wgpu queue, e.g. to upload data to the GPU.
    pub fn queue(&self) -> &wgpu::Queue {
        &self.queue
    }

    /// Acquire a swapchain texture, record the render pass and present.
    fn present(&mut self, draw_triangle: bool) {
        let texture = match self.surface.get_current_texture() {
            wgpu::CurrentSurfaceTexture::Success(texture) => texture,
            wgpu::CurrentSurfaceTexture::Suboptimal(texture) => texture,
            // Minimized/occluded/outdated/lost: skip this frame, the event
            // loop will trigger a redraw once the surface is usable again.
            _ => return,
        };
        let view = texture
            .texture
            .create_view(&wgpu::TextureViewDescriptor::default());

        let mut encoder = self
            .device
            .create_command_encoder(&wgpu::CommandEncoderDescriptor {
                label: Some("renderer command encoder"),
            });
        {
            let mut render_pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("renderer render pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(self.clear_color),
                        store: wgpu::StoreOp::Store,
                    },
                    depth_slice: None,
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
            if draw_triangle {
                render_pass.set_pipeline(&self.pipeline);
                render_pass.draw(0..3, 0..1);
            }
        }

        self.queue.submit([encoder.finish()]);
        self.queue.present(texture);
    }
}
