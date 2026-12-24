import { ref, type Ref } from 'vue'
import { defineStore } from 'pinia'

type ConfigData = {
	[key: string]: string | boolean,
	ws_url: string
	ws_proxy_url: string
	ota_version_url: string,
	backend_url: string,
	token_enable: boolean
	token: string
	device_id: string
}

export const useSettingStore = defineStore('setting', () => {
	// 生成浏览器本地设备 ID（MAC 样式），同一浏览器保持稳定
	const generateDeviceId = (): string => {
		const bytes = new Uint8Array(6);
		crypto.getRandomValues(bytes);
		return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join(":");
	};
	const getLocalDeviceId = (): string => {
		let id = localStorage.getItem("device_id");
		if (!id) {
			id = generateDeviceId();
			localStorage.setItem("device_id", id);
		}
		return id;
	};

	// state
	const sessionId = ref<string>("")
	const deviceId = ref<string>(getLocalDeviceId())
	const wsUrl = ref<string>("")
	const wsProxyUrl = ref<string>("")
	const otaVersionUrl = ref<string>("")
	const backendUrl = ref<string>("")
	const tokenEnable = ref<boolean>(false)
	const token = ref<string>("")
	const visible = ref<boolean>(false)
	
	const configRefMap: Record<string, Ref<string | boolean>> = {
		ws_url: wsUrl,
		ws_proxy_url: wsProxyUrl,
		ota_version_url: otaVersionUrl,
		token_enable: tokenEnable,
		token: token,
		device_id: deviceId
	}

	const fetchConfig = async (): Promise<boolean> => {
        try {
            const response = await fetch(backendUrl.value + "/config")
            const jsonData = await response.json()
            console.log("[useSettingStore][fetchConfig] response: ", jsonData)
            if (!response.ok) {
                throw new Error("Failed to fetch config")
            }
            const { data } = jsonData as { data: ConfigData }
            Object.entries(configRefMap).forEach(([key, ref]) => {
                const value = data[key]
                if (value !== undefined && value !== null) {
                    // 设备身份以浏览器本地为准：服务端的 device_id 是服务端自身 MAC，
                    // 若下发给所有访客，会导致所有浏览器共用同一设备身份
                    if (key === 'device_id') {
                        return;
                    }
                    // 本地服务器和本地代理 IP 默认为当前主机
                    if (key === 'ws_proxy_url' && typeof value === 'string') {
                        // 修改为使用域名而不是IP和端口
                        ref.value = window.location.protocol === 'https:' ? 'wss://webui-ws.imlx.cn:443' : 'ws://webui-ws.imlx.cn:443';
                    } else if (key === 'backend_url' && typeof value === 'string') {
                        // 修改为使用域名而不是IP和端口
                        ref.value = window.location.protocol === 'https:' ? 'https://webui-backend.imlx.cn:443' : 'http://webui-backend.imlx.cn:443';
                    } else {
                        ref.value = value
                    }
                }
            })
            return true;
        } catch (error) {
            console.error("[useSettingStore][fetchConfig]", error)
            return false;
        }
    }

	const saveToLocal = (): boolean => {
		const configJson = {
			ws_url: wsUrl.value,
			ws_proxy_url: wsProxyUrl.value,
			ota_version_url: otaVersionUrl.value,
			backend_url: backendUrl.value,
			token_enable: tokenEnable.value,
			token: token.value,
			device_id: deviceId.value
		}
		const dataOK = Object.entries(configJson).every(
			// token 允许为空：token_enable 关闭时无令牌是合法配置（B8：仓库/缺省不提供可用令牌）
			([key, value]) => value !== "" || (key === "token" && !tokenEnable.value)
		)
		if (dataOK) {
			localStorage.setItem('settings', JSON.stringify(configJson))
			console.log("[useSettingStore][saveToLocal] 配置文件更新成功", configJson)
		} else {
			console.warn("[useSettingStore][saveToLocal] 配置文件数据不完整，未保存", configJson)
		}
		return dataOK
	}

	const updateConfig = (settings: any) => {
		Object.entries(configRefMap).forEach(([key, ref]) => {
			// 设备身份以浏览器本地为准：旧版本 localStorage 里存的是服务端共享 MAC，
			// 不能让它覆盖 store 初始化时生成的本地随机 ID
			if (key === 'device_id') {
				return;
			}
			if (settings[key] !== undefined && settings[key] !== null) {
				ref.value = settings[key]
			}
		})
	}

	const loadFromLocal = (): boolean => {
		const localConfig = localStorage.getItem('settings')
		if (localConfig) {
			updateConfig(JSON.parse(localConfig))
			console.log("[useSettingStore][loadFromLocal] 配置文件加载成功")
			return true
		}
		console.log("[useSettingStore][loadFromLocal] 配置文件不存在")
		return false
	}

	// 初始化默认配置
    const initDefaultConfig = (): void => {
        // 如果localStorage中没有配置，则设置默认配置
        if (!localStorage.getItem('settings')) {
            // 获取当前页面的主机名和协议
            const currentHost = window.location.hostname;
            const currentProtocol = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
            
            const defaultConfig = {
                ws_url: "wss://api.tenclass.net/xiaozhi/v1/",
                ws_proxy_url: `${currentProtocol}//webui-ws.imlx.cn:443`, // 修改为您的域名
                ota_version_url: "https://api.tenclass.net/xiaozhi/ota/",
                backend_url: `${window.location.protocol}//webui-backend.imlx.cn:443`, // 修改为您的域名
                token_enable: true,
                token: "",
                device_id: getLocalDeviceId()
            }
            // 直接设置各个ref的值，确保backendUrl被正确设置
            wsUrl.value = defaultConfig.ws_url;
            wsProxyUrl.value = defaultConfig.ws_proxy_url;
            otaVersionUrl.value = defaultConfig.ota_version_url;
            backendUrl.value = defaultConfig.backend_url;
            tokenEnable.value = defaultConfig.token_enable;
            token.value = defaultConfig.token;
            deviceId.value = defaultConfig.device_id;
            // 不自动保存到localStorage，让用户确认后再保存
            console.log("[useSettingStore][initDefaultConfig] 默认配置已初始化，wsProxyUrl:", wsProxyUrl.value);
            console.log("[useSettingStore][initDefaultConfig] 默认配置已初始化，backendUrl:", backendUrl.value);
        }
    }

	const destoryLocal = () => {
		localStorage.removeItem('settings')
		console.log("[useSettingStore][destoryLocal] 本地缓存配置文件已删除")
	}

	return {
		sessionId,
		deviceId,
		wsUrl,
		wsProxyUrl,
		otaVersionUrl,
		backendUrl,
		tokenEnable,
		token,
		visible,
		updateConfig,
		fetchConfig,
		saveToLocal,
		loadFromLocal,
		initDefaultConfig,
		destoryLocal,
	}
})

