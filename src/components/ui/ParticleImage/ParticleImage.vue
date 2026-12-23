<template>
  <img
    ref="imageParticleRef"
    :src="imageSrc"
    :class="cn('invisible absolute w-0 h-0 overflow-hidden', $props.class)"
    :data-particle-gap="particleGap"
    :data-width="canvasWidth"
    :data-height="canvasHeight"
    :data-gravity="gravity"
    :data-particle-size="particleSize"
    :data-mouse-force="mouseForce"
    :data-renderer="renderer"
    :data-color="color"
    :data-color-arr="colorArr"
    :data-init-position="initPosition"
    :data-init-direction="initDirection"
    :data-fade-position="fadePosition"
    :data-fade-direction="fadeDirection"
    :data-noise="noise"
    :data-responsive-width="responsiveWidth"
    :data-responsive-height="responsiveHeight"
    @load="onImageLoad"
    style="visibility: hidden; position: absolute; width: 0; height: 0;"
  />
</template>

<script lang="ts" setup>
import { cn } from "@/lib/utils";
import {
  inspiraImageParticles,
  type InspiraImageParticle as ImageParticle,
} from "./inspiraImageParticles";
import { ref, onMounted, onUnmounted } from "vue";

type ParticleImageProps = {
  imageSrc: string;
  class?: string;
  canvasWidth?: string;
  canvasHeight?: string;
  gravity?: string;
  particleSize?: string;
  particleGap?: string;
  mouseForce?: string;
  renderer?: "default" | "webgl";
  color?: string;
  colorArr?: number[];
  initPosition?: "random" | "top" | "left" | "bottom" | "right" | "misplaced" | "none";
  initDirection?: "random" | "top" | "left" | "bottom" | "right" | "none";
  fadePosition?: "explode" | "top" | "left" | "bottom" | "right" | "random" | "none";
  fadeDirection?: "random" | "top" | "left" | "bottom" | "right" | "none";
  noise?: number;
  responsiveWidth?: boolean;
  responsiveHeight?: boolean;
};

defineProps<ParticleImageProps>();

let particles: ImageParticle;
const imageParticleRef = ref<HTMLImageElement>();

const onImageLoad = () => {
  const { InspiraImageParticle } = inspiraImageParticles();
  // 注意: 此处不得调用 particles.start()。
  // 库内部会新建 img 重新加载, 加载完成(_onImageLoaded)后自行 start;
  // 提前 start 时内部图片未就绪、_draw 未初始化, 会把 state 置为 running
  // 导致正式 start 被守卫跳过 _animate, 粒子动画永远无法启动
  particles = new InspiraImageParticle(imageParticleRef.value);
};

onUnmounted(() => {
  if (particles) {
    // 先切断库内部图片的 load 回调, 防止「组件已卸载但内部图片随后加载完成」
    // 时 _onImageLoaded 重新 start, 导致 rAF 循环与全局监听器泄漏
    if (particles.image) {
      particles.image.onload = null;
    }
    // 停止 rAF 循环并移除库注册在 document 上的全局监听器
    particles.stop();
  }
});

</script>
