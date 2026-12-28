#define COBJMACROS
#include "renderer.h"
#include <d3d11.h>
#include "shaders.h"

typedef struct {
    ID3D11Texture2D *texture;
    ID3D11RenderTargetView *target;
    ID3D11ShaderResourceView *source;
} Surface;

static ID3D11Device *device;
static ID3D11DeviceContext *ctx;
static ID3D11VertexShader *vs;
static ID3D11PixelShader *fields, *blurH, *blurV, *composite;
static ID3D11SamplerState *sampler;
static ID3D11Buffer *constants;
static Surface a, b, final;
static ID3D11Texture2D *staging;
static HDC dc;
static HBITMAP bitmap;
static HGDIOBJ previous;
static BYTE *bits;
static int width, warp;

#define TRY(expr) do { HRESULT result = (expr); if (FAILED(result)) return result; } while (0)
#define RELEASE(obj) do { if (obj) { IUnknown_Release((IUnknown*)(obj)); (obj) = NULL; } } while (0)

static void release_surface(Surface *s) {
    RELEASE(s->source);
    RELEASE(s->target);
    RELEASE(s->texture);
}

static void release_output(void) {
    if (previous) SelectObject(dc, previous);
    if (bitmap) DeleteObject(bitmap);
    previous = NULL;
    bitmap = NULL;
    bits = NULL;
    release_surface(&final);
    RELEASE(staging);
    width = 0;
}

void renderer_stop(void) {
    if (ctx) ID3D11DeviceContext_ClearState(ctx);
    release_output();
    if (dc) DeleteDC(dc);
    dc = NULL;
    release_surface(&a);
    release_surface(&b);
    RELEASE(constants);
    RELEASE(sampler);
    RELEASE(composite);
    RELEASE(blurH);
    RELEASE(blurV);
    RELEASE(fields);
    RELEASE(vs);
    RELEASE(ctx);
    RELEASE(device);
}

static HRESULT surface(Surface *s, int size, BOOL field) {
    D3D11_TEXTURE2D_DESC d = {0};
    d.Width = d.Height = size;
    d.MipLevels = d.ArraySize = d.SampleDesc.Count = 1;
    d.Format = field ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_B8G8R8A8_UNORM;
    d.BindFlags = D3D11_BIND_RENDER_TARGET | (field ? D3D11_BIND_SHADER_RESOURCE : 0);
    TRY(ID3D11Device_CreateTexture2D(device, &d, NULL, &s->texture));
    TRY(ID3D11Device_CreateRenderTargetView(device, (ID3D11Resource*)s->texture, NULL, &s->target));
    if (field) {
        TRY(ID3D11Device_CreateShaderResourceView(device, (ID3D11Resource*)s->texture, NULL, &s->source));
    } else {
        d.BindFlags = 0;
        d.Usage = D3D11_USAGE_STAGING;
        d.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
        TRY(ID3D11Device_CreateTexture2D(device, &d, NULL, &staging));
    }
    return S_OK;
}

static HRESULT output(int side) {
    release_output();
    TRY(surface(&final, side, FALSE));
    BITMAPINFO info = {0};
    info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth = side;
    info.bmiHeader.biHeight = -side;
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    info.bmiHeader.biCompression = BI_RGB;
    bitmap = CreateDIBSection(dc, &info, DIB_RGB_COLORS, (void**)&bits, NULL, 0);
    if (!bitmap || !bits) return E_OUTOFMEMORY;
    previous = SelectObject(dc, bitmap);
    if (!previous) return E_FAIL;
    width = side;
    return S_OK;
}

HRESULT renderer_start(void) {
    D3D_FEATURE_LEVEL level = D3D_FEATURE_LEVEL_11_0;
    HRESULT hr = E_FAIL;
    for (warp = 0; warp < 2; ++warp) {
        hr = D3D11CreateDevice(NULL, warp ? D3D_DRIVER_TYPE_WARP : D3D_DRIVER_TYPE_HARDWARE,
               NULL, D3D11_CREATE_DEVICE_BGRA_SUPPORT, &level, 1, D3D11_SDK_VERSION,
               &device, NULL, &ctx);
        if (SUCCEEDED(hr)) break;
    }
    TRY(hr);
    TRY(ID3D11Device_CreateVertexShader(device, triangleVS, sizeof(triangleVS), NULL, &vs));
    #define PS(name, shader) TRY(ID3D11Device_CreatePixelShader(device, name, sizeof(name), NULL, &shader))
    PS(buildFields, fields);
    PS(blurFieldH, blurH);
    PS(blurFieldV, blurV);
    PS(compositeCat, composite);
    #undef PS
    D3D11_BUFFER_DESC desc = {0};
    desc.ByteWidth = sizeof(((PetFrame*)0)->uniforms);
    desc.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
    TRY(ID3D11Device_CreateBuffer(device, &desc, NULL, &constants));
    D3D11_SAMPLER_DESC sd = {0};
    sd.Filter = D3D11_FILTER_MIN_MAG_LINEAR_MIP_POINT;
    sd.AddressU = sd.AddressV = sd.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
    sd.ComparisonFunc = D3D11_COMPARISON_NEVER;
    TRY(ID3D11Device_CreateSamplerState(device, &sd, &sampler));
    TRY(surface(&a, FIELD, TRUE));
    TRY(surface(&b, FIELD, TRUE));
    ID3D11DeviceContext_IASetPrimitiveTopology(ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_VSSetShader(ctx, vs, NULL, 0);
    ID3D11DeviceContext_PSSetConstantBuffers(ctx, 0, 1, &constants);
    ID3D11DeviceContext_PSSetSamplers(ctx, 0, 1, &sampler);
    dc = CreateCompatibleDC(NULL);
    return dc ? S_OK : E_FAIL;
}

static void pass(ID3D11PixelShader *shader, Surface *src, Surface *dst, int side) {
    D3D11_VIEWPORT vp = {0, 0, side, side, 0, 1};
    ID3D11ShaderResourceView *none = NULL;
    ID3D11DeviceContext_RSSetViewports(ctx, 1, &vp);
    ID3D11DeviceContext_OMSetRenderTargets(ctx, 1, &dst->target, NULL);
    ID3D11DeviceContext_PSSetShader(ctx, shader, NULL, 0);
    if (src) ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 1, &src->source);
    ID3D11DeviceContext_Draw(ctx, 3, 0);
    if (src) ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 1, &none);
}

HRESULT render(const PetFrame *f, int side) {
    if (side != width) TRY(output(side));
    ID3D11DeviceContext_UpdateSubresource(ctx, (ID3D11Resource*)constants, 0, NULL, f->uniforms, 0, 0);
    pass(fields, NULL, &a, FIELD);
    for (int i = 0; i < 2; ++i) {
        pass(blurH, &a, &b, FIELD);
        pass(blurV, &b, &a, FIELD);
    }
    pass(composite, &a, &final, side);
    ID3D11DeviceContext_OMSetRenderTargets(ctx, 0, NULL, NULL);
    ID3D11DeviceContext_CopyResource(ctx, (ID3D11Resource*)staging, (ID3D11Resource*)final.texture);
    D3D11_MAPPED_SUBRESOURCE map;
    TRY(ID3D11DeviceContext_Map(ctx, (ID3D11Resource*)staging, 0, D3D11_MAP_READ, 0, &map));
    for (int y = 0; y < side; ++y)
        memcpy(bits + y * side * 4, (BYTE*)map.pData + y * map.RowPitch, side * 4);
    ID3D11DeviceContext_Unmap(ctx, (ID3D11Resource*)staging, 0);
    return S_OK;
}

BOOL present(HWND hwnd, int x, int y) {
    POINT dst = {x, y}, src = {0};
    SIZE size = {width, width};
    BLENDFUNCTION blend = {AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    return UpdateLayeredWindow(hwnd, NULL, &dst, &size, dc, &src, 0, &blend, ULW_ALPHA);
}
const unsigned char *pixels(void) { return bits; }
int using_warp(void) { return warp; }
