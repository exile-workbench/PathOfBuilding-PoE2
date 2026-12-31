describe("Squire", function()
	before_each(function()
		newBuild()
		build.characterLevelAutoMode = false
		build.characterLevel = 51
	end)

	local function newItem(base, lines)
		local item = new("Item"):Item("Rarity: RARE\nTest\n" .. base .. "\n" .. (lines or ""))
		build.itemsTab:AddItem(item, true)
		return item
	end

	local function refresh(config)
		for var, value in pairs(config or { }) do
			build.configTab.input[var] = value
		end
		build.configTab:BuildModList()
		build.buildFlag = true
		runCallback("OnFrame")
		return build.calcsTab.mainEnv
	end

	-- A Squire with the given items ({ [slot] = item }) in an item set of his own, using the given socketed gems
	local function summonSquire(items, gems, config)
		local gear = build.itemsTab:NewItemSet(2, "Squire")
		for slotName, item in pairs(items) do
			gear[slotName].selItemId = item.id
		end
		build.skillsTab:PasteSocketGroup("skillId:SquireCompanionPlayer Summon Squire 12/0  1\n" .. (gems or "Ice Strike 12/0  1"))
		build.skillsTab.socketGroupList[1].gemList[1].skillMinionItemSet = gear.id
		return refresh(config)
	end

	it("caps his damage reduction at the monster maximum, not the player's", function()
		local env = summonSquire({ ["Body Armour"] = newItem("Quilted Vest", "+100000 to Armour") })
		assert.are.equals(75, env.minion.output.PhysicalDamageReductionMax)
		assert.are.equals(75, env.minion.output.PhysicalDamageReduction)
		assert.are.equals(90, env.player.output.PhysicalDamageReductionMax)
	end)

	it("has no Mana, and is on Low Mana only by the option", function()
		local env = summonSquire({ ["Gloves"] = newItem("Linen Wraps", "+100 to maximum Mana\n+50 to Intelligence\n60% increased Damage while on Low Mana") })
		assert.are.equals(0, env.minion.output.Mana)
		assert.are.equals(0, env.minion.modDB:Sum("INC", nil, "Damage"))
		assert.are.equals(60, refresh({ squireLowMana = true }).minion.modDB:Sum("INC", nil, "Damage"))
	end)

	it("gives nobody an aura that stands on whether he is on Low Mana", function()
		local items = { ["Helmet"] = newItem("Rusted Greathelm", "While you are not on Low Mana, you and Allies in your Presence have Unholy Might") }
		local env = summonSquire(items)
		assert.is_false(env.player.modDB:Flag(nil, "Condition:UnholyMight") or false)
		env = refresh({ squireLowMana = true })
		assert.is_false(env.player.modDB:Flag(nil, "Condition:UnholyMight") or false)
	end)

	it("has 20% less Stun Threshold than his Life", function()
		local env = summonSquire({ })
		assert.are.near(env.minion.output.Life * 0.8, env.minion.output.StunThreshold, 0.001)
	end)

	it("has all of his Life as Ailment Threshold, the player half of it", function()
		local env = summonSquire({ })
		assert.are.equals(env.minion.output.Life, env.minion.output.AilmentThreshold)
		assert.are.equals(env.player.output.Life * 0.5, env.player.output.AilmentThreshold)
	end)

	it("hits one target 9 times with a slow Whirling Assault, 8 times with a fast one", function()
		local staff = newItem("Bolting Quarterstaff")
		local output = summonSquire({ ["Weapon 1"] = staff }, "Whirling Assault 12/0  1").minion.output
		assert.is_true(output.Time >= 1.7)
		assert.are.near(9, output.HitSpeed / output.Speed, 0.001)

		build.itemsTab.itemSets[2]["Gloves"].selItemId = newItem("Linen Wraps", "50% increased Attack Speed").id
		output = refresh().minion.output
		assert.is_true(output.Time < 1.7)
		assert.are.near(8, output.HitSpeed / output.Speed, 0.001)

		assert.is_true(build.configTab.varControls.whirlingAssaultHits.shown())
		output = refresh({ whirlingAssaultHits = 3 }).minion.output
		assert.are.near(3, output.HitSpeed / output.Speed, 0.001)
	end)

	it("rounds damage taken with Toughness to a whole percent", function()
		-- 0.2 / 1.48 = 0.135
		local env = summonSquire({ ["Gloves"] = newItem("Linen Wraps", "48% increased maximum Life") })
		assert.are.equals(48, env.minion.output.Toughness)
		assert.are.near(0.14, env.minion.output.ChaosTakenDotMult, 0.0001)
	end)

	it("adds the player's movement speed modifier to his own", function()
		build.itemsTab.slots["Boots"]:SetSelItemId(newItem("Rough Greaves", "30% increased Movement Speed").id)
		local plate = newItem("Rusted Cuirass")
		local env = summonSquire({ ["Boots"] = newItem("Rough Greaves", "25% increased Movement Speed"), ["Body Armour"] = plate })
		local penalty = plate.base.armour.MovementPenalty
		assert.is_true(penalty > 0)
		assert.are.equals(1.3, env.player.output.MovementSpeedMod)
		assert.are.near(math.floor((1 + 0.25 + 0.30) * (1 - penalty) * 100 + 0.5) / 100, env.minion.output.MovementSpeedMod, 0.0001)
	end)

	it("regenerates Life only when not damaged in the past 8 seconds", function()
		local env = summonSquire({ })
		assert.are.equals(0, env.minion.output.LifeRegenRecovery)
		env = refresh({ squireNotDamagedRecently = true })
		assert.are.near(env.minion.output.Life * 0.2, env.minion.output.LifeRegenRecovery, 0.1)
	end)

	it("affects the player with the Presence modifiers of his items", function()
		local env = summonSquire({
			["Gloves"] = newItem("Linen Wraps", "Allies in your Presence deal 50% increased Damage\n10% increased Damage"),
			["Boots"] = newItem("Rough Greaves", "You and Allies in your Presence have +20% to Chaos Resistance"),
		})
		local withoutAura = refresh({ playerInSquirePresence = false }).player
		assert.are.equals(0, withoutAura.modDB:Sum("INC", nil, "Damage"))
		local chaosResist = withoutAura.output.ChaosResistTotal

		env = refresh({ playerInSquirePresence = true })
		assert.are.equals(50, env.player.modDB:Sum("INC", nil, "Damage"))
		assert.are.equals(chaosResist + 20, env.player.output.ChaosResistTotal)
		assert.are.equals(10, env.minion.modDB:Sum("INC", nil, "Damage"))
		assert.are.equals(20, env.minion.output.ChaosResistTotal)

		-- The same while the player uses another skill
		build.skillsTab:PasteSocketGroup("Spark 10/0  1")
		build.mainSocketGroup = 2
		env = refresh()
		assert.is_nil(env.minion)
		assert.are.equals(50, env.player.modDB:Sum("INC", nil, "Damage"))
		assert.are.equals(chaosResist + 20, env.player.output.ChaosResistTotal)

		-- A Squire without an item set of his own wears copies of the player's items
		build.skillsTab.socketGroupList[1].gemList[1].skillMinionItemSet = build.itemsTab.activeItemSetId
		build.itemsTab.slots["Gloves"]:SetSelItemId(build.itemsTab.itemSets[2]["Gloves"].selItemId)
		env = refresh()
		assert.are.equals(10, env.player.modDB:Sum("INC", nil, "Damage"))
	end)

	it("gives the player a part of his own weapon's damage, not of the player's", function()
		local env = summonSquire({
			["Weapon 1"] = newItem("Bolting Quarterstaff", "Adds 100 to 200 Cold Damage"),
			["Body Armour"] = newItem("Quilted Vest", "Allies in your Presence gain added Attack Damage equal\nto 12% of your main hand Weapon's damage"),
		})
		local attack = { skillTypes = { [SkillType.Attack] = true } }
		assert.are.equals(12, env.player.modDB:Sum("BASE", attack, "ColdMin"))
		assert.are.equals(24, env.player.modDB:Sum("BASE", attack, "ColdMax"))
		assert.are.equals(0, env.player.modDB:Sum("BASE", { skillTypes = { } }, "ColdMin"))
		assert.are.equals(0, env.minion.modDB:Sum("BASE", attack, "ColdMin"))
	end)

	it("keeps the auras of an item set that is the player's from the player", function()
		-- The gem names no set, so PoB takes the first one: the player's, while another one is active
		local gloves = newItem("Linen Wraps", "Allies in your Presence deal 50% increased Damage")
		local gear = build.itemsTab:NewItemSet(2, "Second")
		build.itemsTab:SetActiveItemSet(gear.id)
		build.itemsTab.itemSets[1]["Gloves"].selItemId = gloves.id
		build.itemsTab.itemSets[1]["Ring 1"].selItemId = newItem("Iron Ring").id
		build.skillsTab:PasteSocketGroup("skillId:SquireCompanionPlayer Summon Squire 12/0  1\nIce Strike 12/0  1")
		assert.are.equals(0, refresh().player.modDB:Sum("INC", nil, "Damage"))
		-- By its title it is his
		build.itemsTab.itemSets[1].title = "My Squire"
		assert.are.equals(50, refresh().player.modDB:Sum("INC", nil, "Damage"))
	end)

	it("has his own share of the Presence modifiers wherever the player stands", function()
		local env = summonSquire({ ["Boots"] = newItem("Rough Greaves", "You and Allies in your Presence have +20% to Chaos Resistance") }, nil, { playerInSquirePresence = false })
		assert.are.equals(20, env.minion.output.ChaosResistTotal)
		local alone = env.player.output.ChaosResistTotal
		assert.are.equals(alone + 20, refresh({ playerInSquirePresence = true }).player.output.ChaosResistTotal)
	end)

	it("counts two weapon damage lines of one item once each", function()
		local line = "\nAllies in your Presence gain added Attack Damage equal\nto 12% of your main hand Weapon's damage"
		local env = summonSquire({
			["Weapon 1"] = newItem("Bolting Quarterstaff", "Adds 100 to 200 Cold Damage"),
			["Body Armour"] = newItem("Quilted Vest", "+10 to maximum Life" .. line .. line),
		})
		assert.are.equals(24, env.player.modDB:Sum("BASE", { skillTypes = { [SkillType.Attack] = true } }, "ColdMin"))
	end)

	it("attacks 1% faster per Soul his gloves eat, up to 50, only by the option", function()
		local env = summonSquire({ ["Weapon 1"] = newItem("Bolting Quarterstaff"), ["Gloves"] = newItem("Tethering Bands", "Eat a Soul when you Hit an enemy with an Open Weakness") })
		assert.is_truthy(build.configTab.varControls.squireSoulEater.shown())
		local speed = env.minion.output.Speed
		assert.are.equals(0, env.minion.modDB:GetMultiplier("SoulEater"))
		env = refresh({ squireSoulEater = 20 })
		assert.are.near(1.2, env.minion.output.Speed / speed, 0.0001)
		assert.are.equals(0, env.player.modDB:GetMultiplier("SoulEater"))
		assert.are.equals(50, refresh({ squireSoulEater = 80 }).minion.modDB:GetMultiplier("SoulEater"))

		-- Without the gloves the option gives nothing
		build.itemsTab.itemSets[2]["Gloves"].selItemId = 0
		assert.are.near(speed, refresh().minion.output.Speed, 0.0001)
	end)

	it("shows the option for ancestral spirits by a support in him, whatever the main skill is", function()
		summonSquire({ ["Weapon 1"] = newItem("Bolting Quarterstaff") }, "Ice Strike 12/0  1\nAncestral Call II 1/0  1")
		assert.is_truthy(build.configTab.varControls.ancestralSpiritHits.shown())
		build.skillsTab:PasteSocketGroup("Spark 10/0  1")
		build.mainSocketGroup = 2
		assert.is_nil(refresh().minion)
		assert.is_truthy(build.configTab.varControls.ancestralSpiritHits.shown())
	end)

	it("is on Low Life only by the option", function()
		local env = summonSquire({ ["Gloves"] = newItem("Linen Wraps", "100% increased Damage while on Low Life") })
		assert.are.equals(0, env.minion.modDB:Sum("INC", nil, "Damage"))
		assert.is_true(build.configTab.varControls.minionsConditionLowLife.shown())
		env = refresh({ minionsConditionLowLife = true })
		assert.are.equals(100, env.minion.modDB:Sum("INC", nil, "Damage"))
	end)
end)
