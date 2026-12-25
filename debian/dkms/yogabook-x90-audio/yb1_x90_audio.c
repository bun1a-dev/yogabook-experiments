// SPDX-License-Identifier: GPL-2.0
/*
 * Describe the audio hardware of the Lenovo Yoga Book YB1-X90F/L, which is missing from its DSDT.
 * Hardware description taken from the YB1-X90 patches by Yauhen Kharuzhy <jekhor@gmail.com>.
 */
#include <linux/acpi.h>
#include <linux/dmi.h>
#include <linux/gpio/consumer.h>
#include <linux/gpio/machine.h>
#include <linux/i2c.h>
#include <linux/irq.h>
#include <linux/module.h>
#include <linux/platform_device.h>
#include <linux/property.h>
#include <sound/soc-acpi.h>
#include <sound/soc-acpi-intel-match.h>

static const struct dmi_system_id yb1_x90_dmi[] = {
	{ .matches = {
		DMI_EXACT_MATCH(DMI_SYS_VENDOR, "Intel Corporation"),
		DMI_EXACT_MATCH(DMI_PRODUCT_NAME, "CHERRYVIEW D1 PLATFORM"),
		DMI_EXACT_MATCH(DMI_PRODUCT_VERSION, "YETI-11"),
	} },
	{ }
};
MODULE_DEVICE_TABLE(dmi, yb1_x90_dmi);

static struct snd_soc_acpi_mach yb1_x90_mach = {
	.id = "10EC5677",
	.drv_name = "cht-yogabook",
	.fw_filename = "intel/fw_sst_22a8.bin",
	.board = "cht-yogabook",
	.sof_tplg_filename = "sof-cht-rt5677.tplg",
};

static struct snd_soc_acpi_mach *yb1_x90_quirk(void *arg)
{
	return &yb1_x90_mach;
}

static struct gpiod_lookup_table yb1_x90_codec_gpios = {
	.dev_id = "i2c-rt5677",
	.table = {
		GPIO_LOOKUP("INT33FF:03", 25, "realtek,reset", GPIO_ACTIVE_LOW),
		GPIO_LOOKUP("INT33FF:03", 18, "realtek,pow-ldo2", GPIO_ACTIVE_HIGH),
		GPIO_LOOKUP("INT33FF:03", 48, "speaker-enable", GPIO_ACTIVE_HIGH),
		GPIO_LOOKUP("rt5677", 2, "speaker-enable2", GPIO_ACTIVE_HIGH),
		GPIO_LOOKUP("rt5677", 4, "headphone-enable", GPIO_ACTIVE_HIGH),
		{ }
	},
};

static struct gpiod_lookup_table yb1_x90_irq_gpios = {
	.dev_id = "yb1-x90-audio",
	.table = {
		GPIO_LOOKUP("INT33FF:00", 91, "rt5677_irq", GPIO_ACTIVE_HIGH),
		GPIO_LOOKUP("INT33FF:00", 77, "ts3a227e_irq", GPIO_ACTIVE_HIGH),
		{ }
	},
};

static const struct property_entry yb1_x90_rt5677_props[] = {
	PROPERTY_ENTRY_BOOL("realtek,lout1-differential"),
	PROPERTY_ENTRY_BOOL("realtek,lout2-differential"),
	PROPERTY_ENTRY_BOOL("realtek,lout3-differential"),
	PROPERTY_ENTRY_BOOL("realtek,in1-differential"),
	PROPERTY_ENTRY_BOOL("realtek,in2-differential"),
	{ }
};
static const struct software_node yb1_x90_rt5677_node = { .properties = yb1_x90_rt5677_props };

static const struct property_entry yb1_x90_ts3a227e_props[] = {
	PROPERTY_ENTRY_U32("ti,micbias", 7),
	{ }
};
static const struct software_node yb1_x90_ts3a227e_node = { .properties = yb1_x90_ts3a227e_props };

static struct platform_device *pdev;

static int yb1_x90_irq(const char *name)
{
	struct gpio_desc *gpiod = devm_gpiod_get(&pdev->dev, name, GPIOD_ASIS);
	int irq;

	if (IS_ERR(gpiod))
		return dev_err_probe(&pdev->dev, PTR_ERR(gpiod), "GPIO %s\n", name);
	gpiod_direction_input(gpiod);
	irq = gpiod_to_irq(gpiod);
	if (irq > 0)
		irq_set_irq_type(irq, IRQ_TYPE_EDGE_FALLING);
	return irq;
}

static int yb1_x90_client(struct i2c_adapter *adap, const char *type, u16 addr,
			  const struct software_node *node, const char *irq_name)
{
	struct i2c_board_info info = { .addr = addr, .dev_name = type, .swnode = node };
	struct i2c_client *client;

	strscpy(info.type, type, sizeof(info.type));
	info.irq = yb1_x90_irq(irq_name);
	if (info.irq < 0)
		return info.irq;
	client = i2c_new_client_device(adap, &info);
	if (IS_ERR(client))
		return dev_err_probe(&pdev->dev, PTR_ERR(client), "I2C client %s\n", type);
	return 0;
}

static int __init yb1_x90_audio_init(void)
{
	struct snd_soc_acpi_mach *mach;
	struct i2c_adapter *adap;
	acpi_handle handle;
	int ret;

	if (!dmi_check_system(yb1_x90_dmi))
		return -ENODEV;
	if (ACPI_FAILURE(acpi_get_handle(NULL, "\\_SB_.PCI0.I2C1", &handle)))
		return -ENODEV;
	adap = i2c_acpi_find_adapter_by_handle(handle);
	if (!adap)
		return -ENODEV;

	pdev = platform_device_register_simple("yb1-x90-audio", PLATFORM_DEVID_NONE, NULL, 0);
	if (IS_ERR(pdev)) {
		ret = PTR_ERR(pdev);
		goto put;
	}
	gpiod_add_lookup_table(&yb1_x90_codec_gpios);
	gpiod_add_lookup_table(&yb1_x90_irq_gpios);

	ret = yb1_x90_client(adap, "rt5677", 0x2c, &yb1_x90_rt5677_node, "rt5677_irq");
	if (!ret)
		ret = yb1_x90_client(adap, "ts3a227e", 0x3b, &yb1_x90_ts3a227e_node, "ts3a227e_irq");
	if (ret)
		pr_err("yb1_x90_audio: setup failed: %d\n", ret);

	for (mach = snd_soc_acpi_intel_cherrytrail_machines; mach->id[0] || mach->comp_ids; mach++)
		if (!strcmp(mach->id, "808622A8"))
			mach->machine_quirk = yb1_x90_quirk;
	/* The machine table and I2C devices now refer to this module, so it stays loaded: no exit. */
	ret = 0;
put:
	put_device(&adap->dev);
	return ret;
}
module_init(yb1_x90_audio_init);

MODULE_DESCRIPTION("Lenovo Yoga Book YB1-X90 audio hardware description");
MODULE_LICENSE("GPL");
