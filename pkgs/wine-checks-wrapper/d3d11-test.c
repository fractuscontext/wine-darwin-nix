// SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
// SPDX-License-Identifier: MIT

// Draws a green triangle over a red background with Direct3D 11, for 300 frames, and reads
// a pixel back from every frame to check that it's green.
//
// Usage: d3d11-test [triangle | integer | fractional_odd | fractional_even | pow2]
// The last four draw the same triangle with tessellation, where the GPU splits it into
// smaller triangles first, and are the ways of splitting that Direct3D has.

#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <string.h>

#define WIDTH 400
#define HEIGHT 300
#define GREEN 0xff00ff00 // alpha, blue, green, red

#define CHECK(call) \
  do { \
    HRESULT hr = (call); \
    if (FAILED(hr)) { \
      printf("FAILED %s: %08lx\n", #call, (unsigned long)hr); \
      exit(1); \
    } \
  } while (0)

// Shaders: vs places the triangle's corners, hs and ds split it, and ps colours it
static const char shaders[] =
    "struct Point { float4 pos : POSITION; };\n"
    "struct Factors { float edge[3] : SV_TessFactor; float inside : SV_InsideTessFactor; };\n"
    "float4 corner(uint i) { return float4(i == 2 ? 3 : -1, i == 1 ? 3 : -1, 0, 1); }\n"
    "float4 vs(uint i : SV_VertexID) : SV_Position { return corner(i); }\n"
    "Point vs_tess(uint i : SV_VertexID) { Point p; p.pos = corner(i); return p; }\n"
    "Factors factors(InputPatch<Point, 3> p) {\n"
    "  Factors f; f.edge[0] = f.edge[1] = f.edge[2] = f.inside = 4; return f; }\n"
    "[domain(\"tri\")] [partitioning(MODE)] [outputtopology(\"triangle_cw\")]\n"
    "[outputcontrolpoints(3)] [patchconstantfunc(\"factors\")]\n"
    "Point hs(InputPatch<Point, 3> p, uint i : SV_OutputControlPointID) { return p[i]; }\n"
    "[domain(\"tri\")]\n"
    "float4 ds(Factors f, float3 at : SV_DomainLocation, const OutputPatch<Point, 3> p) : SV_Position {\n"
    "  return p[0].pos * at.x + p[1].pos * at.y + p[2].pos * at.z; }\n"
    "float4 ps() : SV_Target { return float4(0, 1, 0, 1); }\n";

static ID3DBlob *compile(const char *function, const char *target, const char *mode) {
  char quoted[32];
  snprintf(quoted, sizeof quoted, "\"%s\"", mode);
  D3D_SHADER_MACRO macros[] = {{"MODE", quoted}, {NULL, NULL}};
  ID3DBlob *code, *errors = NULL;
  if (FAILED(D3DCompile(shaders, strlen(shaders), NULL, macros, NULL, function, target, 0, 0, &code, &errors))) {
    printf("%s: %s\n", function, errors ? (char *)ID3D10Blob_GetBufferPointer(errors) : "unknown error");
    exit(1);
  }
  return code;
}

#define DATA(blob) ID3D10Blob_GetBufferPointer(blob)
#define SIZE(blob) ID3D10Blob_GetBufferSize(blob)

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IONBF, 0);
  const char *mode = argc > 1 ? argv[1] : "triangle";
  BOOL tessellate = strcmp(mode, "triangle") != 0;

  HWND window = CreateWindowA("STATIC", "d3d11-test", WS_OVERLAPPEDWINDOW | WS_VISIBLE, 100, 100, WIDTH, HEIGHT,
                              NULL, NULL, NULL, NULL);

  // The GPU (device), the commands sent to it (context) and the images shown in the window
  DXGI_SWAP_CHAIN_DESC desc = {
      .BufferDesc = {.Width = WIDTH, .Height = HEIGHT, .Format = DXGI_FORMAT_R8G8B8A8_UNORM},
      .SampleDesc.Count = 1,
      .BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT,
      .BufferCount = 2,
      .OutputWindow = window,
      .Windowed = TRUE,
      .SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD,
  };
  ID3D11Device *device;
  ID3D11DeviceContext *context;
  IDXGISwapChain *swapchain;
  CHECK(D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &desc,
                                      &swapchain, &device, NULL, &context));

  ID3D11VertexShader *vs;
  ID3D11HullShader *hs = NULL;
  ID3D11DomainShader *ds = NULL;
  ID3D11PixelShader *ps;
  ID3DBlob *code = compile(tessellate ? "vs_tess" : "vs", "vs_5_0", "integer");
  CHECK(ID3D11Device_CreateVertexShader(device, DATA(code), SIZE(code), NULL, &vs));
  code = compile("ps", "ps_5_0", "integer");
  CHECK(ID3D11Device_CreatePixelShader(device, DATA(code), SIZE(code), NULL, &ps));
  if (tessellate) {
    code = compile("hs", "hs_5_0", mode);
    CHECK(ID3D11Device_CreateHullShader(device, DATA(code), SIZE(code), NULL, &hs));
    code = compile("ds", "ds_5_0", mode);
    CHECK(ID3D11Device_CreateDomainShader(device, DATA(code), SIZE(code), NULL, &ds));
  }

  // The image to draw into, and a copy of it that the program can read
  ID3D11Texture2D *image, *copy;
  ID3D11RenderTargetView *target;
  CHECK(IDXGISwapChain_GetBuffer(swapchain, 0, &IID_ID3D11Texture2D, (void **)&image));
  CHECK(ID3D11Device_CreateRenderTargetView(device, (ID3D11Resource *)image, NULL, &target));
  D3D11_TEXTURE2D_DESC copy_desc;
  ID3D11Texture2D_GetDesc(image, &copy_desc);
  copy_desc.Usage = D3D11_USAGE_STAGING;
  copy_desc.BindFlags = 0;
  copy_desc.MiscFlags = 0;
  copy_desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
  CHECK(ID3D11Device_CreateTexture2D(device, &copy_desc, NULL, &copy));

  const float red[4] = {1, 0, 0, 1};
  const D3D11_VIEWPORT viewport = {0, 0, WIDTH, HEIGHT, 0, 1};
  int frames = 300, bad = 0;
  for (int frame = 0; frame < frames; frame++) {
    MSG message;
    while (PeekMessageA(&message, NULL, 0, 0, PM_REMOVE)) DispatchMessageA(&message);

    ID3D11DeviceContext_ClearRenderTargetView(context, target, red);
    ID3D11DeviceContext_OMSetRenderTargets(context, 1, &target, NULL);
    ID3D11DeviceContext_RSSetViewports(context, 1, &viewport);
    ID3D11DeviceContext_IASetPrimitiveTopology(context, tessellate ? D3D11_PRIMITIVE_TOPOLOGY_3_CONTROL_POINT_PATCHLIST
                                                                   : D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_VSSetShader(context, vs, NULL, 0);
    ID3D11DeviceContext_HSSetShader(context, hs, NULL, 0);
    ID3D11DeviceContext_DSSetShader(context, ds, NULL, 0);
    ID3D11DeviceContext_PSSetShader(context, ps, NULL, 0);
    ID3D11DeviceContext_Draw(context, 3, 0);

    ID3D11DeviceContext_CopyResource(context, (ID3D11Resource *)copy, (ID3D11Resource *)image);
    D3D11_MAPPED_SUBRESOURCE pixels;
    CHECK(ID3D11DeviceContext_Map(context, (ID3D11Resource *)copy, 0, D3D11_MAP_READ, 0, &pixels));
    const unsigned *row = (const unsigned *)((const char *)pixels.pData + HEIGHT / 2 * pixels.RowPitch);
    if (row[WIDTH / 2] != GREEN && bad++ == 0) printf("frame %d: pixel is %08x\n", frame, row[WIDTH / 2]);
    ID3D11DeviceContext_Unmap(context, (ID3D11Resource *)copy, 0);
    CHECK(IDXGISwapChain_Present(swapchain, 0, 0));
  }
  printf("%s: %d frames, %d bad\n", mode, frames, bad);
  return bad != 0;
}
