<script lang="ts" setup>
import { ref } from 'vue';

// 国内直达访问提示条
// 展示时机：仅通过 lx.fo（腾讯云新加坡中转入口）访问时展示；其余主机名
// （webui.imlx.cn 国内直达、localhost 开发预览等）一律不展示，
// 保证文案中的链路拓扑断言（新加坡中转→阿里云北京源站）对当前域名恒为真
// 隐私口径（如实、不夸大）：服务器不记录对话内容；常规访问日志仅用于安全与运维排障；
// 本提示条仅用于访问体验优化，自身不收集任何个人信息
const STORAGE_KEY = 'access-notice-dismissed';

// sessionStorage 在禁用站点数据/受限 WebView 中会抛 SecurityError，
// 读取失败按未关闭处理、写入失败静默，不得影响应用挂载（纯展示组件）
const readDismissed = (): boolean => {
  try {
    return sessionStorage.getItem(STORAGE_KEY) === '1';
  } catch {
    return false;
  }
};
const writeDismissed = () => {
  try {
    sessionStorage.setItem(STORAGE_KEY, '1');
  } catch {
    /* 忽略：无法持久记忆时每次展示，属可接受降级 */
  }
};

const currentHost = window.location.hostname;
const visible = ref(currentHost === 'lx.fo' && !readDismissed());

const dismiss = () => {
  visible.value = false;
  writeDismissed();
};
</script>

<template>
  <div v-if="visible" class="access-notice" role="note">
    <p class="access-notice-text">
      您当前通过 <strong>{{ currentHost }}</strong> 访问：该域名解析至
      <strong>腾讯云（新加坡）</strong>服务器，页面资源由新加坡节点中转回
      <strong>阿里云（北京）</strong>源站；国内网络环境下直连
      <strong>webui.imlx.cn</strong>（阿里云北京）通常更快。页面运行于您的浏览器（客户终端），
      服务器不记录您的对话内容，常规访问日志仅用于安全与运维排障；
      本提示仅用于访问体验优化，自身不收集任何个人信息。
    </p>
    <div class="access-notice-actions">
      <a class="access-notice-switch" href="https://webui.imlx.cn">切换国内直达</a>
      <button class="access-notice-close" aria-label="关闭提示" @click="dismiss">×</button>
    </div>
  </div>
</template>

<style scoped lang="less">
.access-notice {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  padding: 0.5rem 1rem;
  background: rgba(20, 24, 32, 0.92);
  border-bottom: 1px solid rgba(255, 255, 255, 0.08);
  color: rgba(255, 255, 255, 0.85);
  font-size: 12px;
  line-height: 1.6;
  z-index: 200;

  .access-notice-text {
    flex: 1;
    margin: 0;

    strong {
      color: #40e0ff;
      font-weight: 600;
    }
  }

  .access-notice-actions {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    flex-shrink: 0;
  }

  .access-notice-switch {
    padding: 0.25rem 0.75rem;
    border-radius: 999px;
    background: rgba(64, 224, 255, 0.15);
    border: 1px solid rgba(64, 224, 255, 0.4);
    color: #40e0ff;
    text-decoration: none;
    white-space: nowrap;
    transition: background 0.2s ease;

    &:hover {
      background: rgba(64, 224, 255, 0.28);
    }
  }

  .access-notice-close {
    width: 22px;
    height: 22px;
    border: none;
    border-radius: 50%;
    background: rgba(255, 255, 255, 0.08);
    color: rgba(255, 255, 255, 0.7);
    font-size: 14px;
    line-height: 1;
    cursor: pointer;

    &:hover {
      background: rgba(255, 255, 255, 0.18);
      color: #fff;
    }
  }
}
</style>
